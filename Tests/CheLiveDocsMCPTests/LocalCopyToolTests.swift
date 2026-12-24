import XCTest
@testable import CheLiveDocsMCP
@testable import LiveDocsCore
import MCP

/// Every request is answered 404; no network.
private struct NoHTTP: HTTPClient {
    func get(_ url: String, headers: [String: String]) async throws -> LiveDocsCore.HTTPResponse {
        LiveDocsCore.HTTPResponse(status: 404, contentType: "text/html", body: Data("nf".utf8))
    }
    func post(_ url: String, body: Data, headers: [String: String]) async throws -> LiveDocsCore.HTTPResponse {
        LiveDocsCore.HTTPResponse(status: 404, contentType: "text/html", body: Data("nf".utf8))
    }
}

/// A locator that finds nothing and counts every lookup.
private final class CountingLocator: LocalCopyLocating, @unchecked Sendable {
    private let lock = NSLock()
    private var _lookups = 0
    var lookups: Int { lock.lock(); defer { lock.unlock() }; return _lookups }
    private func count() { lock.lock(); _lookups += 1; lock.unlock() }
    func copies(ofRepo repo: RepoID) -> [LocalCopy] { count(); return [] }
    func installedPlugin(name: String, marketplace: String) -> LocalCopy? { count(); return nil }
    func clone(ofRepo repo: RepoID) -> LocalCopy? { count(); return nil }
}

/// Counts every request and answers 404.
private final class CountingHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _count = 0
    var count: Int { lock.lock(); defer { lock.unlock() }; return _count }
    func get(_ url: String, headers: [String: String]) async throws -> LiveDocsCore.HTTPResponse {
        lock.lock(); _count += 1; lock.unlock()
        return LiveDocsCore.HTTPResponse(status: 404, contentType: "text/html", body: Data("nf".utf8))
    }
    func post(_ url: String, body: Data, headers: [String: String]) async throws -> LiveDocsCore.HTTPResponse {
        lock.lock(); _count += 1; lock.unlock()
        return LiveDocsCore.HTTPResponse(status: 404, contentType: "text/html", body: Data("nf".utf8))
    }
}

/// A locator that answers one installed plugin.
private struct FixedLocator: LocalCopyLocating {
    let copy: LocalCopy
    func copies(ofRepo repo: RepoID) -> [LocalCopy] { [copy] }
    func installedPlugin(name: String, marketplace: String) -> LocalCopy? {
        copy.copy == "\(name)@\(marketplace)" ? copy : nil
    }
    func clone(ofRepo repo: RepoID) -> LocalCopy? { nil }
}

final class LocalCopyToolTests: XCTestCase {

    private func server(_ locator: CountingLocator) -> CheLiveDocsMCPServer {
        CheLiveDocsMCPServer(engine: DiscoveryEngine(http: NoHTTP(), localCopies: locator), localCopies: locator)
    }

    // spec-example: local-copy-source / malformed repo argument
    func testMalformedRepoArgumentThroughTheTool() async throws {
        let locator = CountingLocator()
        let tool = server(locator)
        let bad: [Value] = [.string("example-org"), .string("example-org/private-tools/extra"),
                            .string("../private-tools"), .string("example-org/private tools"),
                            .int(5), .array([.string("example-org/private-tools")])]
        for value in bad {
            do {
                _ = try await tool.execute(name: "resolve_source", args: ["repo": value])
                XCTFail("accepted \(value)")
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? ""
                XCTAssertTrue(message.contains("owner/name"), "\(value): \(message)")
            }
        }
        XCTAssertEqual(locator.lookups, 0)
        // null is no repo: no error, no local lookup
        _ = try await tool.execute(name: "resolve_source", args: ["library": .string("react"), "repo": .null])
        XCTAssertEqual(locator.lookups, 0)
    }

    // spec-example: local-copy-source / path boundary cases
    func testLocalReadThroughTheTool() async throws {
        let raw = (NSTemporaryDirectory() as NSString).appendingPathComponent("livedocs-tool-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: raw + "/references", withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: raw) }
        try "guide text\n".write(toFile: raw + "/references/guide.md", atomically: true, encoding: .utf8)
        let root = try XCTUnwrap(realpath(raw, nil).map { p -> String in defer { free(p) }; return String(cString: p) })
        let copy = LocalCopy(kind: .plugin, copy: "docs-plugin@example-market", root: root, version: "0.3.0",
                             remoteVersion: nil, remoteNewer: nil, asOf: "last marketplace update",
                             address: "local+plugin://docs-plugin@example-market/", repositoryFolder: "")
        let locator = FixedLocator(copy: copy)
        let http = CountingHTTP()
        let tool = CheLiveDocsMCPServer(engine: DiscoveryEngine(http: http, localCopies: locator), localCopies: locator)
        let text = try await tool.execute(name: "fetch_docs",
                                          args: ["url": .string("local+plugin://docs-plugin@example-market/references/guide.md")])
        XCTAssertEqual(text, "guide text\n")
        XCTAssertEqual(http.count, 0, "reading a local copy makes no network request")
    }

    // spec-example: local-copy-source / two installed plugins of one repository
    func testTwoInstalledPluginsOfOneRepository() async throws {
        let raw = (NSTemporaryDirectory() as NSString).appendingPathComponent("livedocs-two-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: raw, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: raw) }
        let base = try XCTUnwrap(realpath(raw, nil).map { p -> String in defer { free(p) }; return String(cString: p) })
        func write(_ path: String, _ text: String) throws {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                    withIntermediateDirectories: true)
            try text.write(toFile: path, atomically: true, encoding: .utf8)
        }
        let plugins = base + "/claude/plugins", market = plugins + "/marketplaces/example-market"
        let dirA = plugins + "/cache/example-market/docs-a/0.1.0", dirB = plugins + "/cache/example-market/docs-b/0.2.0"
        try write(plugins + "/known_marketplaces.json",
                  #"{"example-market": {"source": {"source": "github", "repo": "example-org/private-tools"}, "installLocation": "\#(market)"}}"#)
        try write(market + "/.claude-plugin/marketplace.json",
                  #"{"name": "example-market", "plugins": [{"name": "docs-a", "source": "./a"}, {"name": "docs-b", "source": "./b"}]}"#)
        try write(dirA + "/README.md", "# a\n")
        try write(dirB + "/README.md", "# b\n")
        try write(plugins + "/installed_plugins.json", #"{"version": 2, "plugins": {"#
                  + #""docs-a@example-market": [{"scope": "user", "installPath": "\#(dirA)", "version": "0.1.0"}], "#
                  + #""docs-b@example-market": [{"scope": "user", "installPath": "\#(dirB)", "version": "0.2.0"}]}}"#)
        let locator = LocalCopyLocator(claudeDir: base + "/claude", cloneRootsFile: base + "/no-clone-roots",
                                       home: base + "/home", git: ProcessGitInfo())
        let tool = CheLiveDocsMCPServer(engine: DiscoveryEngine(http: NoHTTP(), localCopies: locator), localCopies: locator)
        let listed = try await tool.execute(name: "resolve_source", args: ["repo": .string("example-org/private-tools")])
        let a = "local+plugin://docs-a@example-market/", b = "local+plugin://docs-b@example-market/"
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(listed.utf8)) as? [String: Any])
        let urls = (json["sources"] as? [[String: Any]] ?? []).compactMap { $0["url"] as? String }
        XCTAssertEqual(Set(urls), [a, b], listed)
        let readA = try await tool.execute(name: "fetch_docs", args: ["url": .string(a + "README.md")])
        let readB = try await tool.execute(name: "fetch_docs", args: ["url": .string(b + "README.md")])
        XCTAssertEqual(readA, "# a\n")
        XCTAssertEqual(readB, "# b\n")
    }

    // spec-example: local-copy-source / unknown copy
    func testUnknownCopyThroughTheTool() async {
        let address = "local+plugin://missing-plugin@example-market/README.md"
        do {
            _ = try await server(CountingLocator()).execute(name: "fetch_docs", args: ["url": .string(address)])
            XCTFail("an unknown copy was read")
        } catch {
            XCTAssertTrue(((error as? LocalizedError)?.errorDescription ?? "").contains(address))
        }
    }

    /// The string check behind the `repo` argument (the Example is covered through the tool above).
    func testMalformedRepoArgument() {
        for bad in ["example-org", "example-org/private-tools/extra", "../private-tools", "example-org/private tools"] {
            XCTAssertThrowsError(try CheLiveDocsMCPServer.parseRepo(bad), bad) { error in
                let message = (error as? LocalizedError)?.errorDescription ?? ""
                XCTAssertTrue(message.contains("owner/name"), "\(bad): \(message)")
            }
        }
        XCTAssertEqual(try? CheLiveDocsMCPServer.parseRepo("example-org/private-tools"),
                       RepoID(parsing: "example-org/private-tools"))
    }

    /// A caller only sees the parameters the schema lists: resolve_source must offer `repo`.
    func testResolveSourceSchemaOffersRepo() throws {
        let tool = try XCTUnwrap(CheLiveDocsMCPServer.defineTools().first { $0.name == "resolve_source" })
        guard case .object(let schema) = tool.inputSchema,
              case .object(let properties)? = schema["properties"] else { return XCTFail("no properties") }
        XCTAssertNotNil(properties["repo"])
    }

    // spec-example: local-copy-source / repo in the schema
    func testRepoInTheSchema() throws {
        let tool = try XCTUnwrap(CheLiveDocsMCPServer.defineTools().first { $0.name == "resolve_source" })
        guard case .object(let schema) = tool.inputSchema,
              case .object(let properties)? = schema["properties"],
              case .object(let repo)? = properties["repo"] else { return XCTFail("no repo property") }
        guard case .array(let types)? = repo["type"] else { return XCTFail("type is not a list: \(String(describing: repo["type"]))") }
        XCTAssertEqual(Set(types.compactMap { $0.stringValue }), ["string", "null"])
    }

    /// The `local` object rides only on a localCopy source; other sources are unchanged.
    func testLocalObjectOnlyOnLocalCopySources() throws {
        let copy = LocalCopy(kind: .plugin, copy: "docs-plugin@example-market", root: "/nonexistent/root",
                             version: "0.3.0", remoteVersion: "0.4.0", remoteNewer: true,
                             asOf: "last marketplace update", address: "local+plugin://docs-plugin@example-market/",
                             repositoryFolder: "plugin")
        let unknown = LocalCopy(kind: .clone, copy: "/nonexistent/clone", root: "/nonexistent/clone",
                                version: "abc1234", remoteVersion: nil, remoteNewer: nil,
                                asOf: "last fetch", address: "local+clone://example-org/private-tools/", repositoryFolder: nil)
        let sources = [
            DiscoverySource(kind: .localCopy, url: copy.address, fidelity: .high, freshness: .unknown, local: copy),
            DiscoverySource(kind: .localCopy, url: unknown.address, fidelity: .high, freshness: .unknown, local: unknown),
            DiscoverySource(kind: .repoReadme, url: "https://github.com/example-org/public-tools",
                            fidelity: .high, freshness: .live),
        ]
        let json = CheLiveDocsMCPServer().encodeSources(sources)
        let decoded = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let list = try XCTUnwrap(decoded?["sources"] as? [[String: Any]])

        let local = try XCTUnwrap(list[0]["local"] as? [String: Any])
        XCTAssertEqual(local["copy"] as? String, "docs-plugin@example-market")
        XCTAssertEqual(local["version"] as? String, "0.3.0")
        XCTAssertEqual(local["remote_version"] as? String, "0.4.0")
        XCTAssertEqual(local["remote_newer"] as? Bool, true)
        XCTAssertEqual(local["as_of"] as? String, "last marketplace update")
        XCTAssertEqual(local["repository_folder"] as? String, "plugin")

        let unknownLocal = try XCTUnwrap(list[1]["local"] as? [String: Any])
        XCTAssertTrue(unknownLocal["remote_newer"] is NSNull)
        XCTAssertTrue(unknownLocal["remote_version"] is NSNull)
        XCTAssertTrue(unknownLocal["repository_folder"] is NSNull)

        XCTAssertNil(list[2]["local"])
    }
}

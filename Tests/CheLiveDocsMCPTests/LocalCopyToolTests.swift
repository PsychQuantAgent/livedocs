import XCTest
@testable import CheLiveDocsMCP
@testable import LiveDocsCore

final class LocalCopyToolTests: XCTestCase {

    // spec-example: local-copy-source / malformed repo argument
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

    /// The `local` object rides only on a localCopy source; other sources are unchanged.
    func testLocalObjectOnlyOnLocalCopySources() throws {
        let copy = LocalCopy(kind: .plugin, copy: "docs-plugin@example-market", root: "/nonexistent/root",
                             version: "0.3.0", remoteVersion: "0.4.0", remoteNewer: true,
                             asOf: "last marketplace update", address: "local+plugin://docs-plugin@example-market/")
        let unknown = LocalCopy(kind: .clone, copy: "/nonexistent/clone", root: "/nonexistent/clone",
                                version: "abc1234", remoteVersion: nil, remoteNewer: nil,
                                asOf: "last fetch", address: "local+clone://example-org/private-tools/")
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

        let unknownLocal = try XCTUnwrap(list[1]["local"] as? [String: Any])
        XCTAssertTrue(unknownLocal["remote_newer"] is NSNull)
        XCTAssertTrue(unknownLocal["remote_version"] is NSNull)

        XCTAssertNil(list[2]["local"])
    }
}

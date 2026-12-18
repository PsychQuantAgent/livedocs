import XCTest
@testable import LiveDocsCore

/// Exact-URL → status; anything unrouted is 404 text/html. No network.
private struct StatusHTTP: HTTPClient {
    let ok: Set<String>
    func get(_ url: String, headers: [String: String]) async throws -> HTTPResponse {
        HTTPResponse(status: ok.contains(url) ? 200 : 404, contentType: "text/html", body: Data("page".utf8))
    }
    func post(_ url: String, body: Data, headers: [String: String]) async throws -> HTTPResponse {
        HTTPResponse(status: 404, contentType: "text/html", body: Data())
    }
}

/// A locator that records every lookup and answers from a fixed list.
private final class RecordingLocator: LocalCopyLocating, @unchecked Sendable {
    private let lock = NSLock()
    private var _lookups: [String] = []
    let answer: [LocalCopy]
    init(answer: [LocalCopy] = []) { self.answer = answer }
    var lookups: [String] { lock.lock(); defer { lock.unlock() }; return _lookups }
    private func record(_ s: String) { lock.lock(); _lookups.append(s); lock.unlock() }
    func copies(ofRepo repo: RepoID) -> [LocalCopy] { record("copies \(repo)"); return answer }
    func installedPlugin(name: String, marketplace: String) -> LocalCopy? { record("plugin \(name)@\(marketplace)"); return nil }
    func clone(ofRepo repo: RepoID) -> LocalCopy? { record("clone \(repo)"); return nil }
}

private let pluginCopy = LocalCopy(kind: .plugin, copy: "docs-plugin@example-market", root: "/nonexistent/root",
                                   version: "0.3.0", remoteVersion: "0.3.0", remoteNewer: false,
                                   asOf: "last marketplace update",
                                   address: "local+plugin://docs-plugin@example-market/")

final class LocalCopyEngineTests: XCTestCase {

    // spec-example: local-copy-source / public repository with an installed copy
    func testPublicRepositoryWithAnInstalledCopy() async {
        let locator = RecordingLocator(answer: [pluginCopy])
        let engine = DiscoveryEngine(http: StatusHTTP(ok: ["https://github.com/example-org/public-tools"]),
                                     localCopies: locator)
        let sources = await engine.resolveSources(.init(repo: RepoID(parsing: "example-org/public-tools")))
        XCTAssertEqual(sources.map(\.kind), [.repoReadme])
        XCTAssertEqual(sources.first?.url, "https://github.com/example-org/public-tools")
        XCTAssertFalse(sources.contains { $0.kind == .localCopy })
        XCTAssertEqual(locator.lookups, [])
    }

    // spec-example: local-copy-source / private repository with an installed copy
    func testPrivateRepositoryWithAnInstalledCopy() async {
        let locator = RecordingLocator(answer: [pluginCopy])
        let engine = DiscoveryEngine(http: StatusHTTP(ok: []), localCopies: locator)
        let sources = await engine.resolveSources(.init(repo: RepoID(parsing: "example-org/private-tools")))
        let local = sources.filter { $0.kind == .localCopy }
        XCTAssertEqual(local.count, 1)
        XCTAssertEqual(local.first?.url, "local+plugin://docs-plugin@example-market/")
        XCTAssertEqual(local.first?.fidelity, .high)
        XCTAssertEqual(local.first?.local, pluginCopy)
        XCTAssertEqual(locator.lookups, ["copies example-org/private-tools"])
    }

    // spec-example: local-copy-source / unreadable repository without a local copy
    func testUnreadableRepositoryWithoutALocalCopy() async {
        let engine = DiscoveryEngine(http: StatusHTTP(ok: []), localCopies: RecordingLocator(answer: []))
        let sources = await engine.resolveSources(.init(repo: RepoID(parsing: "example-org/private-tools")))
        XCTAssertFalse(sources.contains { $0.kind == .localCopy })
        XCTAssertFalse(sources.contains { $0.kind == .repoReadme })
    }

    // spec-example: local-copy-source / no repo argument
    func testNoRepoArgument() async {
        let locator = RecordingLocator(answer: [pluginCopy])
        let engine = DiscoveryEngine(http: StatusHTTP(ok: []), localCopies: locator)
        _ = await engine.resolveSources(.init(library: "react"))
        XCTAssertEqual(locator.lookups, [])
    }
}

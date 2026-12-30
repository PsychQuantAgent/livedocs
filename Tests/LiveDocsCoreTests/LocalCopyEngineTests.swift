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

/// Answers every GET with one status (or fails without an answer) and records the URLs asked for.
private final class ProbeHTTP: HTTPClient, @unchecked Sendable {
    struct NoAnswer: Error {}
    private let lock = NSLock()
    /// Every request: method, URL and headers, GET and POST alike.
    private var _requests: [(method: String, url: String, headers: [String: String])] = []
    let status: Int?
    init(status: Int?) { self.status = status }
    var requests: [(method: String, url: String, headers: [String: String])] {
        lock.lock(); defer { lock.unlock() }; return _requests
    }
    func get(_ url: String, headers: [String: String]) async throws -> HTTPResponse {
        lock.withLock { _requests.append(("GET", url, headers)) }
        guard let status else { throw NoAnswer() }
        return HTTPResponse(status: status, contentType: "text/html", body: Data("page".utf8))
    }
    func post(_ url: String, body: Data, headers: [String: String]) async throws -> HTTPResponse {
        lock.withLock { _requests.append(("POST", url, headers)) }
        return HTTPResponse(status: 404, contentType: "text/html", body: Data())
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
                                   address: "local+plugin://docs-plugin@example-market/", repositoryFolder: "")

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

    // spec-example: local-copy-source / anonymous probe answers
    func testAnonymousProbeAnswers() async {
        let page = "https://github.com/example-org/private-tools"
        // status (nil = the request fails without an answer), whether the page is listed
        let rows: [(Int?, Bool)] = [(200, true), (204, true), (404, false), (429, false), (500, false), (nil, false)]
        for (status, readable) in rows {
            let http = ProbeHTTP(status: status)
            let engine = DiscoveryEngine(http: http, localCopies: RecordingLocator(answer: [pluginCopy]))
            let sources = await engine.resolveSources(.init(repo: RepoID(parsing: "example-org/private-tools")))
            let label = status.map(String.init) ?? "no answer"
            // one anonymous GET for the page, nothing else
            XCTAssertEqual(http.requests.map(\.method), ["GET"], label)
            XCTAssertEqual(http.requests.map(\.url), [page], label)
            let sent = Set(http.requests.flatMap { $0.headers.keys.map { $0.lowercased() } })
            XCTAssertFalse(sent.contains("authorization"), label)
            XCTAssertFalse(sent.contains("cookie"), label)
            if readable {
                XCTAssertEqual(sources.map(\.kind), [.repoReadme], label)
                XCTAssertEqual(sources.first?.url, page, label)
            } else {
                XCTAssertEqual(sources.map(\.kind), [.localCopy], label)
                XCTAssertEqual(sources.first?.url, "local+plugin://docs-plugin@example-market/", label)
            }
        }
    }

    // spec-example: local-copy-source / anonymous client
    func testAnonymousClient() async throws {
        for cfg in [URLSessionHTTPClient().configuration,
                    URLSessionHTTPClient(timeout: 10, maxResponseBytes: 1_000_000,
                                         protocolClasses: [RecordingTransport.self]).configuration] {
            XCTAssertFalse(cfg.httpShouldSetCookies)
            XCTAssertEqual(cfg.httpCookieAcceptPolicy, .never)
            XCTAssertNil(cfg.httpCookieStorage)
            XCTAssertNil(cfg.urlCredentialStorage)
        }
        let client = URLSessionHTTPClient(timeout: 10, maxResponseBytes: 1_000_000, protocolClasses: [RecordingTransport.self])
        RecordingTransport.reset()
        // an address that needs no name lookup; the transport answers, so nothing leaves the machine
        _ = try await client.get("https://140.82.112.4/example-org/private-tools", headers: [:])
        _ = try await client.get("https://140.82.112.4/example-org/private-tools", headers: [:])
        XCTAssertEqual(RecordingTransport.headers.map { $0.keys.sorted() }, [["User-Agent"], ["User-Agent"]])
    }
}

/// A transport that answers 200 with a cookie and records the headers of every request.
final class RecordingTransport: URLProtocol {
    // the loading thread writes, the test reads
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _headers: [[String: String]] = []
    static var headers: [[String: String]] { lock.withLock { _headers } }
    static func reset() { lock.withLock { _headers = [] } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let sent = request.allHTTPHeaderFields ?? [:]
        RecordingTransport.lock.withLock { RecordingTransport._headers.append(sent) }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Set-Cookie": "s=1; Path=/", "Content-Type": "text/plain"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("ok".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

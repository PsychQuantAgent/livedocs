import XCTest
@testable import CheLiveDocsMCP

/// `ProcessGitInfo` against real git repositories: a bare `origin` and clones of it,
/// built in a temporary directory with the user's git configuration switched off.
final class GitInfoTests: XCTestCase {
    private var base = ""

    override func setUpWithError() throws {
        let raw = (NSTemporaryDirectory() as NSString).appendingPathComponent("livedocs-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: raw, withIntermediateDirectories: true)
        base = (raw as NSString).resolvingSymlinksInPath
        guard ProcessRunner.resolveExecutable("git") != nil else { throw XCTSkip("git is not installed") }
    }

    override func tearDown() { try? FileManager.default.removeItem(atPath: base) }

    /// Run git with no global or system configuration; fail the test when it fails.
    @discardableResult
    private func git(_ args: [String], in dir: String? = nil, file: StaticString = #filePath, line: UInt = #line) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ProcessRunner.resolveExecutable("git")!)
        p.arguments = (dir.map { ["-C", $0] } ?? []) + ["-c", "user.name=t", "-c", "user.email=t@example.com",
                                                       "-c", "init.defaultBranch=main", "-c", "commit.gpgsign=false"] + args
        var env = ProcessInfo.processInfo.environment
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"; env["GIT_CONFIG_NOSYSTEM"] = "1"
        p.environment = env
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        try? p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0, "git \(args.joined(separator: " "))", file: file, line: line)
        return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    private func commit(_ dir: String, _ name: String) {
        try? name.write(toFile: dir + "/" + name, atomically: true, encoding: .utf8)
        git(["add", name], in: dir)
        git(["commit", "-q", "-m", name], in: dir)
    }

    // spec-example: local-copy-source / no other repository
    func testNoOtherRepository() throws {
        // the outer repository's branch is two commits behind its origin, so the outer
        // answers are a commit and 2: an inner reading that leaks shows up in both
        let origin = base + "/origin.git", work = base + "/work", outer = base + "/outer", inner = base + "/outer/inner"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, outer])
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: outer)
        XCTAssertEqual(ProcessGitInfo().commitsBehindUpstream(of: outer), 2)
        try FileManager.default.createDirectory(atPath: inner + "/.git", withIntermediateDirectories: true)
        let info = ProcessGitInfo()
        XCTAssertNil(info.head(of: inner))
        XCTAssertNil(info.commitsBehindUpstream(of: inner))
    }

    // spec-example: local-copy-source / upstream kinds
    func testUpstreamKinds() {
        let origin = base + "/origin.git", work = base + "/work", behind = base + "/behind", fresh = base + "/fresh"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, behind])
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: behind)
        git(["clone", "-q", origin, fresh])

        let info = ProcessGitInfo()
        // origin/main, which the last fetch moved two commits ahead
        XCTAssertEqual(info.commitsBehindUpstream(of: behind), 2)
        // origin/main, with nothing new
        XCTAssertEqual(info.commitsBehindUpstream(of: fresh), 0)
        // the local branch main as the upstream
        git(["checkout", "-q", "-b", "feature"], in: fresh)
        git(["branch", "-q", "--set-upstream-to=main"], in: fresh)
        XCTAssertNil(info.commitsBehindUpstream(of: fresh))
        // no upstream
        git(["checkout", "-q", "-b", "lonely"], in: fresh)
        XCTAssertNil(info.commitsBehindUpstream(of: fresh))
        // the version is the commit HEAD names
        XCTAssertEqual(info.head(of: behind), git(["rev-parse", "HEAD"], in: behind).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

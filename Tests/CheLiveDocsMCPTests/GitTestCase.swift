import XCTest
@testable import CheLiveDocsMCP

/// A temporary directory and git, run with no global or system configuration, for tests
/// that need real repositories.
class GitTestCase: XCTestCase {
    var base = ""

    override func setUpWithError() throws {
        let raw = (NSTemporaryDirectory() as NSString).appendingPathComponent("livedocs-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: raw, withIntermediateDirectories: true)
        let real = realpath(raw, nil)!   // the real path, as a clone's `copy` reports it
        base = String(cString: real); free(real)
        guard ProcessRunner.resolveExecutable("git") != nil else { throw XCTSkip("git is not installed") }
    }

    override func tearDown() { try? FileManager.default.removeItem(atPath: base) }

    /// Run git with no global or system configuration; fail the test when it fails.
    @discardableResult
    func git(_ args: [String], in dir: String? = nil, file: StaticString = #filePath, line: UInt = #line) -> String {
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

    func commit(_ dir: String, _ name: String) {
        try? name.write(toFile: dir + "/" + name, atomically: true, encoding: .utf8)
        git(["add", name], in: dir)
        git(["commit", "-q", "-m", name], in: dir)
    }

    func rev(_ dir: String, _ name: String = "HEAD") -> String {
        git(["rev-parse", name], in: dir).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

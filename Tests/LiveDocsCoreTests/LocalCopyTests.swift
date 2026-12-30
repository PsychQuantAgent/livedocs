import XCTest
@testable import LiveDocsCore

/// A git reader that answers from fixed values — no process is run.
struct FakeGit: GitInfoReading {
    var head: String? = "abc1234"
    var behind: Int? = 0
    func head(of directory: String) -> String? { head }
    func upstream(of directory: String) -> UpstreamState? { behind.map { UpstreamState(commit: "def5678", ahead: $0) } }
}

/// A git reader that counts how often it is asked; it answers nothing.
final class CountingGit: GitInfoReading, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }
    private func count() { lock.lock(); _calls += 1; lock.unlock() }
    func head(of directory: String) -> String? { count(); return "abc1234" }
    func upstream(of directory: String) -> UpstreamState? { count(); return UpstreamState(commit: "abc1234", ahead: 0) }
}

/// A locator that finds nothing and counts every lookup.
final class CountingLocator: LocalCopyLocating, @unchecked Sendable {
    private let lock = NSLock()
    private var _lookups = 0
    var lookups: Int { lock.lock(); defer { lock.unlock() }; return _lookups }
    private func count() { lock.lock(); _lookups += 1; lock.unlock() }
    func copies(ofRepo repo: RepoID) -> [LocalCopy] { count(); return [] }
    func installedPlugin(name: String, marketplace: String) -> LocalCopy? { count(); return nil }
    func clone(ofRepo repo: RepoID) -> LocalCopy? { count(); return nil }
}

/// A throwaway machine: a Claude directory with marketplace and install records,
/// a home directory for clones, and a clone-roots file. Every path is under one
/// temporary directory that the test removes.
final class LocalCopyFixture {
    let base: String
    let claudeDir: String
    let home: String
    let cloneRootsFile: String

    init() throws {
        let raw = (NSTemporaryDirectory() as NSString).appendingPathComponent("livedocs-local-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: raw, withIntermediateDirectories: true)
        base = LocalPath.real(raw)!   // the real path, which is what a clone's `copy` reports
        claudeDir = base + "/claude"
        home = base + "/home"
        cloneRootsFile = base + "/config/livedocs/clone-roots"
        try FileManager.default.createDirectory(atPath: claudeDir + "/plugins/cache", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    }

    func remove() { try? FileManager.default.removeItem(atPath: base) }

    func write(_ path: String, _ text: String) throws {
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                withIntermediateDirectories: true)
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// A marketplace whose source is `repo` (a `github` source), listing the plugins given
    /// as name → (source JSON, version or nil).
    func marketplace(_ name: String, repo: String, plugins: [(String, String, String?)]) throws {
        let location = claudeDir + "/plugins/marketplaces/\(name)"
        var known = (try? JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: claudeDir + "/plugins/known_marketplaces.json")))) as? [String: Any] ?? [:]
        known[name] = ["source": ["source": "github", "repo": repo], "installLocation": location]
        try write(claudeDir + "/plugins/known_marketplaces.json",
                  String(decoding: try JSONSerialization.data(withJSONObject: known), as: UTF8.self))
        let entries = plugins.map { p -> String in
            let version = p.2.map { #", "version": "\#($0)""# } ?? ""
            return #"{"name": "\#(p.0)", "source": \#(p.1)\#(version)}"#
        }
        try write(location + "/.claude-plugin/marketplace.json",
                  #"{"name": "\#(name)", "plugins": [\#(entries.joined(separator: ", "))]}"#)
    }

    /// Install `plugin@marketplace` at `version`; returns the install directory.
    @discardableResult
    func install(_ plugin: String, _ marketplace: String, version: String, installPath: String? = nil,
                 createDir: Bool = true) throws -> String {
        let dir = installPath ?? claudeDir + "/plugins/cache/\(marketplace)/\(plugin)/\(version)"
        if createDir { try write(dir + "/README.md", "# \(plugin)\n") }
        var installed = (try? JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: claudeDir + "/plugins/installed_plugins.json")))) as? [String: Any]
            ?? ["version": 2, "plugins": [String: Any]()]
        var plugins = installed["plugins"] as? [String: Any] ?? [:]
        plugins["\(plugin)@\(marketplace)"] = [["scope": "user", "installPath": dir, "version": version]]
        installed["plugins"] = plugins
        try write(claudeDir + "/plugins/installed_plugins.json",
                  String(decoding: try JSONSerialization.data(withJSONObject: installed), as: UTF8.self))
        return dir
    }

    /// A git clone at `dir` whose origin is `origin`.
    func clone(at dir: String, origin: String) throws {
        try write(dir + "/.git/config", """
        [core]
        \trepositoryformatversion = 0
        [remote "origin"]
        \turl = \(origin)
        \tfetch = +refs/heads/*:refs/remotes/origin/*
        """)
        try write(dir + "/README.md", "# clone\n")
    }

    /// Replace the install records of `plugin@marketplace` with the given install paths.
    func installRecords(_ plugin: String, _ marketplace: String, paths: [String], version: String) throws {
        for dir in paths { try write(dir + "/README.md", "# \(plugin)\n") }
        var installed = (try? JSONSerialization.jsonObject(
            with: Data(contentsOf: URL(fileURLWithPath: claudeDir + "/plugins/installed_plugins.json")))) as? [String: Any]
            ?? ["version": 2, "plugins": [String: Any]()]
        var plugins = installed["plugins"] as? [String: Any] ?? [:]
        plugins["\(plugin)@\(marketplace)"] = paths.map { ["scope": "user", "installPath": $0, "version": version] }
        installed["plugins"] = plugins
        try write(claudeDir + "/plugins/installed_plugins.json",
                  String(decoding: try JSONSerialization.data(withJSONObject: installed), as: UTF8.self))
    }

    func cloneRoots(_ lines: [String]) throws { try write(cloneRootsFile, lines.joined(separator: "\n") + "\n") }

    func locator(git: GitInfoReading = FakeGit(), gitEntryLimit: Int = 100_000) -> LocalCopyLocator {
        LocalCopyLocator(claudeDir: claudeDir, cloneRootsFile: cloneRootsFile, home: home, git: git,
                         gitEntryLimit: gitEntryLimit)
    }
}

final class LocalCopyTests: XCTestCase {
    var fx: LocalCopyFixture!

    override func setUpWithError() throws { fx = try LocalCopyFixture() }
    override func tearDown() { fx.remove() }

    private func repo(_ s: String) -> RepoID { RepoID(parsing: s)! }

    // spec-example: local-copy-source / identity comparisons
    func testIdentityComparisons() throws {
        let github = #"{"source": "github", "repo": "example-org/docs-repo"}"#
        // looked-up repo, marketplace source repo, plugin source (JSON), found
        let rows: [(String, String, String, Bool)] = [
            ("example-org/private-tools", "example-org/private-tools", #""./plugin""#, true),
            ("Example-Org/Private-Tools", "example-org/private-tools", #""./plugin""#, true),
            ("example-org/private-tools", "example-org/private-tools-extra", #""./plugin""#, false),
            ("example-org/private", "example-org/private-tools", #""./plugin""#, false),
            ("example-org/docs-repo", "example-org/market", github, true),
            ("example-org/market", "example-org/market", github, false),
            ("example-org/private-tools", "example-org/private-tools", #"".""#, true),
            ("example-org/private-tools", "example-org/private-tools", #""plugins/tools""#, false),
            ("example-org/private-tools", "example-org/private-tools", #""../tools""#, false),
            ("example-org/private-tools", "example-org/private-tools", "\"./\u{301}plugin\"", true),
            ("example-org/private-tools", "example-org/market", #"{"source": "github"}"#, false),
            ("example-org/private-tools", "example-org/market",
             #"{"source": "npm", "url": "https://github.com/example-org/private-tools"}"#, false),
            ("example-org/private-tools", "example-org/market",
             #"{"source": "git-subdir", "url": "https://github.com/example-org/private-tools.git", "path": "plugin"}"#, true),
            ("example-org/private-tools", "example-org/market",
             #"{"source": "url", "url": "https://github.com/example-org/private-tools.git"}"#, true),
            ("example-org/private-tools", "example-org/market",
             #"{"source": "url", "url": " https://github.com/example-org/private-tools.git"}"#, false),
            ("example-org/private-tools", "example-org/market",
             #"{"source": "url", "url": "https://github.com/example-org/private-tools/"}"#, false),
        ]
        for (looked, marketRepo, source, found) in rows {
            let f = try LocalCopyFixture()
            defer { f.remove() }
            try f.marketplace("market-a", repo: marketRepo, plugins: [("p1", source, nil)])
            try f.install("p1", "market-a", version: "0.1.0")
            XCTAssertEqual(f.locator().copies(ofRepo: repo(looked)).map(\.copy), found ? ["p1@market-a"] : [],
                           "\(looked) / \(marketRepo) / \(source)")
        }
    }

    // spec-example: local-copy-source / identity comparisons
    func testGitMarketplaceSource() throws {
        let target = repo("example-org/private-tools")
        // a `git` marketplace source with a GitHub url names the marketplace's repository
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            let location = f.claudeDir + "/plugins/marketplaces/market-g"
            try f.write(f.claudeDir + "/plugins/known_marketplaces.json",
                        #"{"market-g": {"source": {"source": "git", "url": "https://github.com/example-org/private-tools.git"}, "installLocation": "\#(location)"}}"#)
            try f.write(location + "/.claude-plugin/marketplace.json",
                        #"{"name": "market-g", "plugins": [{"name": "p1", "source": "./plugin"}]}"#)
            try f.install("p1", "market-g", version: "0.1.0")
            XCTAssertEqual(f.locator().copies(ofRepo: target).map(\.copy), ["p1@market-g"])
        }
    }

    // spec-example: local-copy-source / listing changed after install
    func testListingChangedAfterInstall() throws {
        try fx.marketplace("example-market", repo: "example-org/market",
                           plugins: [("docs-plugin", #"{"source": "github", "repo": "example-org/old-tools"}"#, nil)])
        let dir = try fx.install("docs-plugin", "example-market", version: "0.3.0")
        XCTAssertEqual(fx.locator().copies(ofRepo: repo("example-org/old-tools")).map(\.copy), ["docs-plugin@example-market"])
        // the marketplace's listing now names another repository for the same plugin
        try fx.marketplace("example-market", repo: "example-org/market",
                           plugins: [("docs-plugin", #"{"source": "github", "repo": "example-org/new-tools"}"#, nil)])
        XCTAssertEqual(fx.locator().copies(ofRepo: repo("example-org/old-tools")), [])
        let now = fx.locator().copies(ofRepo: repo("example-org/new-tools"))
        XCTAssertEqual(now.map(\.copy), ["docs-plugin@example-market"])
        XCTAssertEqual(now.first?.root, LocalPath.real(dir))
        XCTAssertEqual(now.first?.version, "0.3.0")
    }

    // spec-example: local-copy-source / unreadable records yield no copy
    func testUnreadableRecordsYieldNoCopy() throws {
        let target = repo("example-org/private-tools")
        try fx.marketplace("market-a", repo: "example-org/private-tools", plugins: [("p1", #""./plugin""#, nil)])

        // installed_plugins.json missing
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // installed_plugins.json is not JSON
        try fx.write(fx.claudeDir + "/plugins/installed_plugins.json", "{not json")
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // known_marketplaces.json has no entry for the plugin's marketplace
        try? FileManager.default.removeItem(atPath: fx.claudeDir + "/plugins/installed_plugins.json")
        try fx.install("p9", "market-unknown", version: "0.1.0")
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // install directory does not exist
        try? FileManager.default.removeItem(atPath: fx.claudeDir + "/plugins/installed_plugins.json")
        try fx.install("p1", "market-a", version: "0.1.0", createDir: false)
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // install directory's real path is outside the plugin cache directory
        try? FileManager.default.removeItem(atPath: fx.claudeDir + "/plugins/installed_plugins.json")
        try fx.install("p1", "market-a", version: "0.1.0", installPath: fx.base + "/elsewhere/p1")
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // install directory is the plugin cache directory itself
        try? FileManager.default.removeItem(atPath: fx.claudeDir + "/plugins/installed_plugins.json")
        try fx.install("p1", "market-a", version: "0.1.0", installPath: fx.claudeDir + "/plugins/cache")
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])

        // two installations of the plugin with different install directories
        try fx.installRecords("p1", "market-a", paths: [fx.claudeDir + "/plugins/cache/market-a/p1/0.1.0",
                                                         fx.claudeDir + "/plugins/cache/market-a/p1/0.2.0"],
                              version: "0.1.0")
        XCTAssertEqual(fx.locator().copies(ofRepo: target), [])
        // the same two records pointing at one directory are one installation
        try fx.installRecords("p1", "market-a", paths: [fx.claudeDir + "/plugins/cache/market-a/p1/0.1.0",
                                                         fx.claudeDir + "/plugins/cache/market-a/p1/0.1.0"],
                              version: "0.1.0")
        XCTAssertEqual(fx.locator().copies(ofRepo: target).map(\.copy), ["p1@market-a"])

        // the marketplace's source is a local directory: no source repository
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            let location = f.claudeDir + "/plugins/marketplaces/market-d"
            try f.write(f.claudeDir + "/plugins/known_marketplaces.json",
                        #"{"market-d": {"source": {"source": "directory", "path": "/somewhere"}, "installLocation": "\#(location)"}}"#)
            try f.write(location + "/.claude-plugin/marketplace.json",
                        #"{"name": "market-d", "plugins": [{"name": "p1", "source": "./plugin"}]}"#)
            try f.install("p1", "market-d", version: "0.1.0")
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
        // a space in the plugin part of the key
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs plugin", #""./plugin""#, nil)])
            try f.install("docs plugin", "example-market", version: "0.1.0")
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
        // two records with one install directory but different versions
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("market-a", repo: "example-org/private-tools", plugins: [("p1", #""./plugin""#, nil)])
            let dir = try f.install("p1", "market-a", version: "0.1.0")
            let records = #"[{"scope": "user", "installPath": "\#(dir)", "version": "0.1.0"}, "#
                + #"{"scope": "user", "installPath": "\#(dir)", "version": "0.2.0"}]"#
            try f.write(f.claudeDir + "/plugins/installed_plugins.json",
                        #"{"version": 2, "plugins": {"p1@market-a": "# + records + "}}")
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
        // the marketplace's plugin list names the plugin twice, with different sources
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("market-a", repo: "example-org/private-tools",
                              plugins: [("p1", #""./plugin""#, nil),
                                        ("p1", #"{"source": "github", "repo": "example-org/other-tools"}"#, nil)])
            try f.install("p1", "market-a", version: "0.1.0")
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
        // an install path holding NUL, whose part before it is a real install directory
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("market-a", repo: "example-org/private-tools", plugins: [("p1", #""./plugin""#, nil)])
            let dir = try f.install("p1", "market-a", version: "0.1.0")
            let installed: [String: Any] = ["version": 2, "plugins": ["p1@market-a": [
                ["scope": "user", "installPath": dir + "\u{0}/elsewhere", "version": "0.1.0"]]]]
            try f.write(f.claudeDir + "/plugins/installed_plugins.json",
                        String(decoding: try JSONSerialization.data(withJSONObject: installed), as: UTF8.self))
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
        // a record without a version
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("market-a", repo: "example-org/private-tools", plugins: [("p1", #""./plugin""#, nil)])
            let dir = try f.install("p1", "market-a", version: "0.1.0")
            try f.write(f.claudeDir + "/plugins/installed_plugins.json",
                        #"{"version": 2, "plugins": {"p1@market-a": [{"scope": "user", "installPath": "\#(dir)"}]}}"#)
            XCTAssertEqual(f.locator().copies(ofRepo: target), [])
        }
    }

    // spec-example: local-copy-source / clone lookup cases
    func testCloneLookupCases() throws {
        let target = repo("example-org/private-tools")
        let clone = fx.home + "/code/private-tools"
        try fx.clone(at: clone, origin: "https://github.com/example-org/private-tools.git")

        // absent clone-roots file
        XCTAssertNil(fx.locator().clone(ofRepo: target))
        // the parent directory listed
        try fx.cloneRoots(["~/code"])
        XCTAssertEqual(fx.locator().clone(ofRepo: target)?.copy, clone)
        // the clone itself listed
        try fx.cloneRoots(["~/code/private-tools"])
        XCTAssertEqual(fx.locator().clone(ofRepo: target)?.copy, clone)
        // relative path ignored, although a clone is there relative to the working directory
        let relative = "livedocs-relative-\(UUID().uuidString)"
        let relativeClone = FileManager.default.currentDirectoryPath + "/" + relative + "/private-tools"
        try fx.clone(at: relativeClone, origin: "https://github.com/example-org/private-tools.git")
        defer { try? FileManager.default.removeItem(atPath: FileManager.default.currentDirectoryPath + "/" + relative) }
        try fx.cloneRoots([relative, "code"])
        XCTAssertNil(fx.locator().clone(ofRepo: target))
        // comment line ignored
        try fx.cloneRoots(["# ~/code"])
        XCTAssertNil(fx.locator().clone(ofRepo: target))

        // two levels down is not searched
        try FileManager.default.removeItem(atPath: clone)
        try fx.clone(at: fx.home + "/code/group/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])
        XCTAssertNil(fx.locator().clone(ofRepo: target))

        // git@ form with different case matches
        try FileManager.default.removeItem(atPath: fx.home + "/code/group")
        try fx.clone(at: clone, origin: "git@github.com:Example-Org/private-tools.git")
        XCTAssertEqual(fx.locator().clone(ofRepo: target)?.copy, clone)

        // another host does not match
        try FileManager.default.removeItem(atPath: clone)
        try fx.clone(at: clone, origin: "https://gitlab.com/example-org/private-tools.git")
        XCTAssertNil(fx.locator().clone(ofRepo: target))

        // the home directory itself is a clone: never used
        try FileManager.default.removeItem(atPath: clone)
        try fx.clone(at: fx.home, origin: "https://github.com/example-org/private-tools.git")
        try fx.cloneRoots(["~"])
        XCTAssertNil(fx.locator().clone(ofRepo: target))
        // written as an absolute path it is listed, and the home check refuses it
        try fx.cloneRoots([fx.home])
        XCTAssertNil(fx.locator().clone(ofRepo: target))
        try fx.cloneRoots([fx.home + "/"])
        XCTAssertNil(fx.locator().clone(ofRepo: target))
    }

    // spec-example: local-copy-source / clone lookup cases
    func testCloneLookupCasesOfNamesLinksAndConfig() throws {
        let target = repo("example-org/private-tools")

        // a clone whose name starts with `.`
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/.private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code/.private-tools")
        }
        // a symbolic link in the listed directory to a clone elsewhere
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/elsewhere/private-tools", origin: "https://github.com/example-org/private-tools")
            try FileManager.default.createDirectory(atPath: f.home + "/code", withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: f.home + "/code/link",
                                                       withDestinationPath: f.home + "/elsewhere/private-tools")
            try f.cloneRoots(["~/code"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // `.git` is a symbolic link to a `.git` directory
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.base + "/realgit", origin: "https://github.com/example-org/private-tools")
            try f.write(f.home + "/code/private-tools/README.md", "# clone\n")
            try FileManager.default.createSymbolicLink(atPath: f.home + "/code/private-tools/.git",
                                                       withDestinationPath: f.base + "/realgit/.git")
            try f.cloneRoots(["~/code"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // `[Remote "origin"]` with a quoted url and a trailing comment
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.write(f.home + "/code/private-tools/.git/config", """
            [core]
            \trepositoryformatversion = 0
            [Remote "origin"]
            \tURL = "git@github.com:example-org/private-tools.git" ; the canonical remote
            """)
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code/private-tools")
        }
        // `.git/config` as a symbolic link to a config file inside the clone, and one over 1,000,000 bytes
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            let dir = f.home + "/code/private-tools"
            try f.write(dir + "/real.config", "[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n")
            try FileManager.default.createDirectory(atPath: dir + "/.git", withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(atPath: dir + "/.git/config", withDestinationPath: dir + "/real.config")
            try f.cloneRoots(["~/code"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
            try FileManager.default.removeItem(atPath: dir + "/.git/config")
            try f.write(dir + "/.git/config", "[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n"
                        + "# " + String(repeating: "x", count: 1_000_000) + "\n")
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // `.git/config` that is a directory, not a regular file
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try FileManager.default.createDirectory(atPath: f.home + "/code/private-tools/.git/config", withIntermediateDirectories: true)
            try f.cloneRoots(["~/code"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // a line holding a NUL character is ignored: a system call would read only `~/code`
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code\u{0}/elsewhere"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
            // the cut-short path would be the clone itself
            try f.cloneRoots(["~/code/private-tools\u{0}/elsewhere"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // CRLF line endings: the CR before each line feed is dropped
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.write(f.cloneRootsFile, "# roots\r\n~/code\r\n")
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code/private-tools")
        }
        // `~` alone is not expanded, even when the home directory holds a clone directly
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~"])
            XCTAssertNil(f.locator().clone(ofRepo: target))
        }
        // `~/` is judged by bytes: a folder whose name starts with a combining mark
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/\u{301}code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/\u{301}code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/\u{301}code/private-tools")
        }
        // a clone-roots file path holding NUL names no file
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code"])
            let loc = LocalCopyLocator(claudeDir: f.claudeDir, cloneRootsFile: f.cloneRootsFile + "\u{0}x",
                                       home: f.home, git: FakeGit())
            XCTAssertNil(loc.clone(ofRepo: target))
        }
        // U+2028 belongs to the folder's name; only a line feed ends a line
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.clone(at: f.home + "/code\u{2028}x/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code\u{2028}x"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code\u{2028}x/private-tools")
        }
        // user information: a space is not allowed; letters, a token and a digit port are
        for (origin, found) in [("https://us er@github.com/example-org/private-tools", false),
                                ("https://user:token@github.com:443/example-org/private-tools.git", true)] {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: origin)
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target) != nil, found, origin)
        }
        // a listed line with a trailing space names that folder, not the one without the space
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code /private-tools", origin: "https://github.com/example-org/private-tools")
            try f.clone(at: f.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code "])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code /private-tools")
        }
        // other schemes and hosts, and a port that is not digits
        for origin in ["git://github.com/example-org/private-tools.git",
                       "https://github.com.example.net/example-org/private-tools",
                       "https://github.com:x/example-org/private-tools",
                       "https://github.com/example-org/private-tools/"] {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: origin)
            try f.cloneRoots(["~/code"])
            XCTAssertNil(f.locator().clone(ofRepo: target), origin)
        }
    }

    // spec-example: local-copy-source / origin values
    func testOriginValues() throws {
        let target = repo("example-org/private-tools")
        let lines: [(String, Bool)] = [
            ("\turl = \"https://github.com/example-org/private-tools.git\" # main remote", true),
            ("\turl = https://github.com/example-org/private-\\\ntools", true),
            ("\turl = https://github.com/example-org/private-toolsx\\b", false),
            ("\u{FEFF}\turl = https://github.com/example-org/private-tools", true),
            ("\turl = https://github.com/example-org/other-tools\n\turl = https://github.com/example-org/private-tools", false),
            ("\turl = \" https://github.com/example-org/private-tools\"", false),
            ("\turl = \\\n\t    https://github.com/example-org/private-tools", true),
            ("HEADER [remote \"origin\" ]\n\turl = https://github.com/example-org/private-tools", false),
            ("HEADER [remote\"origin\"]\n\turl = https://github.com/example-org/private-tools", false),
            ("HEADER [core ]\n[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools", false),
            ("HEADER [core]\n\tbare # note\n[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools", false),
            ("HEADER [remote\r\"origin\"]\n\turl = https://github.com/example-org/private-tools", true),
            ("\turl = https://github.com/example-org/private-tools\u{0C}", false),
        ]
        for (line, found) in lines {
            let f = try LocalCopyFixture(); defer { f.remove() }
            // a byte order mark belongs at the very start of the file
            let text = line.hasPrefix("HEADER ")
                ? String(line.dropFirst("HEADER ".count)) + "\n"
                : line.hasPrefix("\u{FEFF}")
                ? "\u{FEFF}[remote \"origin\"]\n" + line.dropFirst() + "\n"
                : "[remote \"origin\"]\n" + line + "\n"
            try f.write(f.home + "/code/private-tools/.git/config", text)
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target) != nil, found, line)
        }
    }

    // spec-example: local-copy-source / data outside the clone
    func testTooManyEntriesInGit() throws {
        // the limit is 100,000 entries; the locator takes it as a parameter, so a small
        // limit exercises the same rule without writing 100,000 files
        try fx.write(fx.home + "/code/private-tools/.git/config",
                     "[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n")
        for name in ["HEAD", "description", "packed-refs"] { try fx.write(fx.home + "/code/private-tools/.git/" + name, "x\n") }
        try fx.cloneRoots(["~/code"])
        let git = CountingGit()
        let copy = fx.locator(git: git, gitEntryLimit: 3).copies(ofRepo: repo("example-org/private-tools")).first
        XCTAssertEqual(copy?.kind, .clone)
        XCTAssertNil(copy?.remoteNewer)
        XCTAssertEqual(git.calls, 0)
        // within the limit, git is asked
        let within = CountingGit()
        _ = fx.locator(git: within, gitEntryLimit: 100).copies(ofRepo: repo("example-org/private-tools"))
        XCTAssertEqual(within.calls, 2)
    }

    // spec-example: local-copy-source / clone order
    func testCloneOrder() throws {
        let target = repo("example-org/private-tools")
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/a/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.clone(at: f.home + "/b/private-tools", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/b", "~/a"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/b/private-tools")
        }
        do {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/zeta", origin: "https://github.com/example-org/private-tools")
            try f.clone(at: f.home + "/code/alpha", origin: "https://github.com/example-org/private-tools")
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target)?.copy, f.home + "/code/alpha")
        }
    }

    // spec-example: local-copy-source / origin values
    func testByteOrderMarkInConfigText() throws {
        // the locator's file read already drops a leading byte order mark; the parser
        // drops it too, so text that still holds one reads the same
        let config = try XCTUnwrap(GitConfig.parse("\u{FEFF}[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n"))
        XCTAssertEqual(GitConfig.originURL(config), "https://github.com/example-org/private-tools")
    }

    // spec-example: local-copy-source / escapes in origin
    func testEscapesInOrigin() throws {
        let config = try XCTUnwrap(GitConfig.parse("[remote \"origin\"]\n\turl = https://github.com/example-org/private-toolsx\\b\n"))
        XCTAssertEqual(GitConfig.originURL(config), "https://github.com/example-org/private-toolsx\u{8}")
    }

    // spec-example: local-copy-source / byte-wise root
    func testByteWiseRoot() {
        let composed = "/copies/caf\u{E9}", decomposed = "/copies/cafe\u{301}"
        XCTAssertFalse(LocalPath.isInside(decomposed + "/guide.md", root: composed))
        XCTAssertFalse(LocalPath.isInside(decomposed, root: composed))
        XCTAssertTrue(LocalPath.isInside(composed + "/guide.md", root: composed))
    }

    // spec-example: local-copy-source / origin values
    func testCommentBytesOutsideUTF8() throws {
        // git reads its config as bytes: a Latin-1 comment does not spoil a valid origin
        let config = Data("[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n# caf".utf8)
            + Data([0xE9]) + Data("\n".utf8)
        try FileManager.default.createDirectory(atPath: fx.home + "/code/private-tools/.git", withIntermediateDirectories: true)
        try config.write(to: URL(fileURLWithPath: fx.home + "/code/private-tools/.git/config"))
        try fx.cloneRoots(["~/code"])
        XCTAssertEqual(fx.locator().clone(ofRepo: repo("example-org/private-tools"))?.copy, fx.home + "/code/private-tools")
    }

    // spec-example: local-copy-source / clone order
    func testCloneOrderByBytes() throws {
        // made through mkdir so that the names keep exactly these bytes; as Swift strings `äa`
        // sorts first, by bytes `a` + U+0308 + `x` does
        let code = fx.home + "/code"
        try FileManager.default.createDirectory(atPath: code, withIntermediateDirectories: true)
        for name in ["\u{E4}a", "a\u{308}x"] {
            XCTAssertEqual(mkdir(code + "/" + name, 0o755), 0)
            XCTAssertEqual(mkdir(code + "/" + name + "/.git", 0o755), 0)
            let fd = open(code + "/" + name + "/.git/config", O_CREAT | O_WRONLY, 0o644)
            XCTAssertGreaterThanOrEqual(fd, 0)
            let text = Array("[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n".utf8)
            XCTAssertEqual(write(fd, text, text.count), text.count)
            close(fd)
        }
        try fx.cloneRoots(["~/code"])
        let found = fx.locator().clone(ofRepo: repo("example-org/private-tools"))?.copy
        XCTAssertEqual(found.map { Array($0.utf8) }, Array((code + "/a\u{308}x").utf8))
    }

    // spec-example: local-copy-source / home that cannot be placed
    func testHomeThatCannotBePlaced() throws {
        try fx.clone(at: fx.base + "/roots/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots([fx.base + "/roots"])
        let target = repo("example-org/private-tools")
        let locked = fx.base + "/locked"
        try FileManager.default.createDirectory(atPath: locked + "/home", withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }
        let cases: [(String, String, Bool)] = [
            ("an existing directory", fx.home, true),
            ("a path that does not exist", fx.base + "/missing-home", true),
            // the part before the NUL names nothing, so a call that cut the path there would see no home
            ("a path holding a NUL character", fx.base + "/missing-home\u{0}x", false),
            ("a directory inside a directory the server cannot search", locked + "/home", false),
        ]
        for (label, home, found) in cases {
            let locator = LocalCopyLocator(claudeDir: fx.claudeDir, cloneRootsFile: fx.cloneRootsFile, home: home, git: FakeGit())
            XCTAssertEqual(locator.clone(ofRepo: target) != nil, found, label)
        }
    }

    // spec-example: local-copy-source / clone lookup cases
    func testSSHOriginForms() throws {
        let target = repo("example-org/private-tools")
        for (origin, found) in [("ssh://git@github.com/example-org/private-tools.git", true),
                                ("GIT@github.com:example-org/private-tools.git", false),
                                ("git@GitHub.com:example-org/private-tools.git", true),
                                // only letters fold: a control byte that ORs to `.` is not a dot
                                ("git@github\u{0E}com:example-org/private-tools.git", false)] {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.clone(at: f.home + "/code/private-tools", origin: origin)
            try f.cloneRoots(["~/code"])
            XCTAssertEqual(f.locator().clone(ofRepo: target) != nil, found, origin)
        }
    }

    // spec-example: local-copy-source / data outside the clone
    func testDataOutsideTheClone() throws {
        let origin = "[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n"
        let cases: [(String, String?)] = [
            (origin + "[include]\n\tpath = ../shared.config\n", nil),
            (origin + "[includeIf \"gitdir:~/\"]\n\tpath = ../shared.config\n", nil),
            (origin, "objects/info/alternates"),
            (origin, "commondir"),
            (origin + "[include]\n", nil),
            (origin + "[extensions]\n\tworktreeConfig = true\n", nil),
            (origin, "objects -> link"),
            (origin, "config.worktree"),
            (origin + "\tpartialclonefilter = blob:none\n", nil),
            (origin + "[extensions]\n\tworktreeConfig = false\n", nil),
            (origin, "objects/info/http-alternates"),
            (origin, "unreadable file"),
            (origin + "[remote.x \"origin\"]\n\tpromisor = true\n", nil),
            (origin + "[extensions]\n\tpartialClone = origin\n", nil),
        ]
        for (config, extra) in cases {
            let f = try LocalCopyFixture(); defer { f.remove() }
            let dir = f.home + "/code/private-tools"
            try f.write(dir + "/.git/config", config)
            if extra == "objects -> link" {
                try FileManager.default.createDirectory(atPath: f.base + "/store/objects", withIntermediateDirectories: true)
                try FileManager.default.createSymbolicLink(atPath: dir + "/.git/objects", withDestinationPath: f.base + "/store/objects")
            } else if extra == "unreadable file" {
                try f.write(dir + "/.git/HEAD", "ref: refs/heads/main\n")
                try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: dir + "/.git/HEAD")
            } else if let extra { try f.write(dir + "/.git/" + extra, "/elsewhere/objects\n") }
            try f.cloneRoots(["~/code"])
            let git = CountingGit()
            let copy = f.locator(git: git).copies(ofRepo: repo("example-org/private-tools")).first
            let label = config + " / " + (extra ?? "-")
            XCTAssertEqual(copy?.kind, .clone, label)
            XCTAssertNil(copy?.version, label)
            XCTAssertNil(copy?.remoteNewer, label)
            XCTAssertEqual(git.calls, 0, label)
        }
    }

    // spec-example: local-copy-source / origin values
    func testNULInGitConfig() throws {
        let bytes = Array("[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n[include \"path".utf8)
            + [0] + Array("x\"]\n\tanything = ../shared.config\n".utf8)
        XCTAssertNil(GitConfig.parse(bytes: bytes))
        // git cuts the key's name at the NUL and reads an include
        let file = fx.home + "/nul-case"
        try Data(bytes).write(to: URL(fileURLWithPath: file))
        XCTAssertEqual(try gitConfig(["config", "-f", file, "--get", "include.path"]).url, "../shared.config")
        let dir = fx.home + "/code/private-tools/.git"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try Data(bytes).write(to: URL(fileURLWithPath: dir + "/config"))
        try fx.cloneRoots(["~/code"])
        let git = CountingGit()
        XCTAssertNil(fx.locator(git: git).clone(ofRepo: repo("example-org/private-tools")))
        XCTAssertEqual(git.calls, 0)
    }

    // spec-example: local-copy-source / clone lookup cases
    func testCopyOfACloneIsItsRealPath() throws {
        try fx.clone(at: fx.base + "/elsewhere/private-tools", origin: "https://github.com/example-org/private-tools")
        try FileManager.default.createSymbolicLink(atPath: fx.home + "/code", withDestinationPath: fx.base + "/elsewhere")
        try fx.cloneRoots(["~/code"])
        XCTAssertEqual(fx.locator().clone(ofRepo: repo("example-org/private-tools"))?.copy, fx.base + "/elsewhere/private-tools")
    }

    // spec-example: local-copy-source / settings that are none of these
    func testSettingsThatAreNoneOfThese() throws {
        // each names a key git does not read as an include, a partial clone or a worktree config
        for extra in ["[extensions \"tools\"]\n\tworktreeConfig = true\n",
                      "[extensions \"tools\"]\n\tpartialClone = origin\n",
                      "[remote]\n\tpromisor = true\n",
                      "[include \"x\"]\n\tpath = ../shared.config\n",
                      "[includeIf]\n\tpath = ../shared.config\n"] {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.write(f.home + "/code/private-tools/.git/config",
                        "[remote \"origin\"]\n\turl = https://github.com/example-org/private-tools\n" + extra)
            try f.cloneRoots(["~/code"])
            let git = CountingGit()
            let copy = f.locator(git: git).copies(ofRepo: repo("example-org/private-tools")).first
            XCTAssertEqual(copy?.version, "abc1234", extra)
            XCTAssertGreaterThan(git.calls, 0, extra)
        }
    }

    // spec-example: local-copy-source / partial clone
    func testPartialClone() throws {
        try fx.write(fx.home + "/code/private-tools/.git/config", """
        [remote "origin"]
        \turl = https://github.com/example-org/private-tools
        \tpromisor = true
        """)
        try fx.cloneRoots(["~/code"])
        let git = CountingGit()
        let copy = fx.locator(git: git).copies(ofRepo: repo("example-org/private-tools")).first
        XCTAssertEqual(copy?.kind, .clone)
        XCTAssertNil(copy?.version)
        XCTAssertNil(copy?.remoteNewer)
        XCTAssertEqual(git.calls, 0)
    }

    // spec-example: local-copy-source / plugin before clone
    func testPluginBeforeClone() throws {
        try fx.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", #""./plugin""#, nil)])
        try fx.install("docs-plugin", "example-market", version: "0.3.0")
        try fx.clone(at: fx.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])

        let copies = fx.locator().copies(ofRepo: repo("example-org/private-tools"))
        XCTAssertEqual(copies.map(\.copy), ["docs-plugin@example-market"])
        XCTAssertEqual(copies.map(\.kind), [.plugin])
        XCTAssertEqual(copies.map(\.address), ["local+plugin://docs-plugin@example-market/"])
    }

    // spec-example: local-copy-source / plugin version comparison
    func testPluginVersionComparison() throws {
        let cases: [(String, String?, Bool?)] = [
            ("0.3.0", "0.3.0", false),
            ("0.3.0", "0.4.0", true),
            ("0.10.0", "0.9.0", false),
            ("0.3.0", nil, nil),
            ("0.3.0", "latest", nil),
            ("1.99999999999999999999.0", "1.100000000000000000000.0", true),
            ("0.010.0", "0.10.0", false),
        ]
        for (installed, listed, expected) in cases {
            let f = try LocalCopyFixture()
            defer { f.remove() }
            try f.marketplace("example-market", repo: "example-org/private-tools",
                              plugins: [("docs-plugin", #""./plugin""#, listed)])
            try f.install("docs-plugin", "example-market", version: installed)
            let copy = f.locator().copies(ofRepo: repo("example-org/private-tools")).first
            XCTAssertNotNil(copy, "installed \(installed)")
            XCTAssertEqual(copy?.version, installed)
            XCTAssertEqual(copy?.remoteVersion, listed)
            XCTAssertEqual(copy?.remoteNewer, expected, "installed \(installed), listed \(listed ?? "absent")")
            XCTAssertEqual(copy?.asOf, "last marketplace update")
        }
    }

    // spec-example: local-copy-source / where a copy sits in its repository
    func testWhereACopySitsInItsRepository() throws {
        let url = #""url": "https://github.com/example-org/private-tools.git""#
        let rows: [(source: String, market: [String: String], metadata: String, folder: String?)] = [
            (#"".""#, [:], "", ""), (#""./""#, [:], "", ""),
            (#""./plugin""#, [:], "", "plugin"), (#""./plugin/""#, [:], "", "plugin"),
            (#""./plugins/docs""#, [:], "", "plugins/docs"),
            (#""./a/../b""#, [:], "", nil), (#""./a\nb""#, [:], "", nil),
            (#"{"source": "github", "repo": "example-org/private-tools"}"#, [:], "", ""),
            (#"{"source": "url", \#(url)}"#, [:], "", ""),
            (#"{"source": "github", "repo": "example-org/private-tools", "path": "x"}"#, [:], "", nil),
            (#"{"source": "git-subdir", \#(url), "path": "plugin"}"#, [:], "", "plugin"),
            (#"{"source": "git-subdir", \#(url)}"#, [:], "", nil),
            (#""./plugin""#, ["path": "lists/marketplace.json"], "", nil),
            (#""./plugin""#, [:], #""metadata": {"pluginRoot": "./plugins"}, "#, nil),
        ]
        for row in rows {
            let f = try LocalCopyFixture(); defer { f.remove() }
            try f.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", row.source, nil)])
            let plugins = f.claudeDir + "/plugins", location = plugins + "/marketplaces/example-market"
            let source = ["source": "github", "repo": "example-org/private-tools"].merging(row.market) { $1 }
            try f.write(plugins + "/known_marketplaces.json", String(decoding: try JSONSerialization.data(withJSONObject:
                ["example-market": ["source": source, "installLocation": location]]), as: UTF8.self))
            try f.write(location + "/.claude-plugin/marketplace.json",
                        #"{"name": "example-market", \#(row.metadata)"plugins": [{"name": "docs-plugin", "source": \#(row.source)}]}"#)
            try f.install("docs-plugin", "example-market", version: "0.3.0")
            let copy = try XCTUnwrap(f.locator().copies(ofRepo: repo("example-org/private-tools")).first, row.source)
            XCTAssertEqual(copy.repositoryFolder, row.folder, "\(row.source) \(row.market) \(row.metadata)")
        }
        try fx.clone(at: fx.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])
        XCTAssertEqual(fx.locator().copies(ofRepo: repo("example-org/private-tools")).first?.repositoryFolder, "")
    }

    // spec-example: local-copy-source / clone upstream comparison
    func testCloneUpstreamComparison() throws {
        try fx.clone(at: fx.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])
        let cases: [(Int?, Bool?)] = [(0, false), (3, true), (nil, nil)]
        for (behind, expected) in cases {
            let copy = fx.locator(git: FakeGit(head: "abc1234", behind: behind))
                .copies(ofRepo: repo("example-org/private-tools")).first
            XCTAssertEqual(copy?.kind, .clone)
            XCTAssertEqual(copy?.version, "abc1234")
            XCTAssertEqual(copy?.remoteNewer, expected, "behind \(String(describing: behind))")
            XCTAssertEqual(copy?.remoteVersion, behind == nil ? nil : "def5678")
            XCTAssertEqual(copy?.asOf, "last fetch")
            XCTAssertEqual(copy?.address, "local+clone://example-org/private-tools/")
        }
    }

    // MARK: - Reading

    /// An installed plugin `docs-plugin@example-market` whose root holds the files the
    /// read tests use; returns the root.
    private func readableCopy() throws -> String {
        try fx.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", #""./plugin""#, nil)])
        let root = try fx.install("docs-plugin", "example-market", version: "0.3.0")
        try fx.write(root + "/references/guide.md", "guide text\n")
        try fx.write(fx.base + "/outside/secret.md", "secret\n")
        try FileManager.default.createSymbolicLink(atPath: root + "/references/link-out",
                                                   withDestinationPath: fx.base + "/outside/secret.md")
        try FileManager.default.createSymbolicLink(atPath: root + "/references/link-in",
                                                   withDestinationPath: root + "/references/guide.md")
        return root
    }

    private func read(_ path: String) throws -> String {
        try LocalCopyReader.read(address: "local+plugin://docs-plugin@example-market/" + path,
                                 locator: fx.locator(), maxBytes: 200_000)
    }

    // spec-example: local-copy-source / path boundary cases
    func testPathBoundaryCases() throws {
        let root = try readableCopy()
        XCTAssertEqual(try read("references/guide.md"), "guide text\n")
        XCTAssertEqual(try read("references/"), "guide.md\nlink-in\nlink-out")
        XCTAssertEqual(try read(""), "README.md\nreferences/")
        // a sibling file that exists: refused for the path, not for a missing file
        try fx.write(root + "/../other-plugin/secret.md", "sibling secret\n")
        XCTAssertThrowsError(try read("../other-plugin/secret.md")) { error in
            let e = error as? LocalCopyError
            XCTAssertTrue(e == .hiddenPath("local+plugin://docs-plugin@example-market/../other-plugin/secret.md")
                       || e == .outsideRoot("local+plugin://docs-plugin@example-market/../other-plugin/secret.md"), "\(error)")
        }
        XCTAssertThrowsError(try read("references/link-out")) { error in
            XCTAssertEqual(error as? LocalCopyError,
                           .outsideRoot("local+plugin://docs-plugin@example-market/references/link-out"))
        }
        XCTAssertEqual(try read("references/link-in"), "guide text\n")
        // an absolute path is refused as such, although the copy holds `etc/hosts`
        try fx.write(root + "/etc/hosts", "copy's own hosts\n")
        XCTAssertThrowsError(try read("/etc/hosts")) { error in
            XCTAssertEqual(error as? LocalCopyError, .outsideRoot("local+plugin://docs-plugin@example-market//etc/hosts"))
        }
        // a path holding NUL is malformed, although the part before it is a real file
        XCTAssertThrowsError(try read("references/guide.md\u{0}.txt")) { error in
            XCTAssertEqual(error as? LocalCopyError,
                           .malformedAddress("local+plugin://docs-plugin@example-market/references/guide.md\u{0}.txt"))
        }
        // a chain of links that passes outside the root and ends inside it
        try FileManager.default.createSymbolicLink(atPath: fx.base + "/outside/round",
                                                   withDestinationPath: root + "/references/guide.md")
        try FileManager.default.createSymbolicLink(atPath: root + "/references/link-round",
                                                   withDestinationPath: fx.base + "/outside/round")
        XCTAssertEqual(try read("references/link-round"), "guide text\n")
        // a file at the root whose name starts with a combining mark
        try fx.write(root + "/\u{301}note.md", "accent note\n")
        XCTAssertEqual(try read("\u{301}note.md"), "accent note\n")

        // hidden components: requested, and reached through a link inside the root
        try fx.write(root + "/.git/config", "[remote \"origin\"]\n\turl = https://user:token@github.com/o/r\n")
        try fx.write(root + "/references/.env", "TOKEN=x\n")
        try FileManager.default.createSymbolicLink(atPath: root + "/references/link-git",
                                                   withDestinationPath: root + "/.git/config")
        for hidden in [".git/config", "references/.env", "references/link-git"] {
            XCTAssertThrowsError(try read(hidden), hidden)
        }

        // larger than 10,000,000 bytes: a sparse file, nothing is written
        FileManager.default.createFile(atPath: root + "/big.bin", contents: nil)
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: root + "/big.bin"))
        try handle.truncate(atOffset: 10_000_001)
        try handle.close()
        XCTAssertThrowsError(try read("big.bin")) { error in
            XCTAssertEqual(error as? LocalCopyError, .tooLarge("local+plugin://docs-plugin@example-market/big.bin"))
        }

        // a named pipe: refused without waiting for a writer. Should a read block on it,
        // opening the pipe for writing below lets it end, so the suite never hangs.
        XCTAssertEqual(mkfifo(root + "/pipe", 0o600), 0)
        let done = expectation(description: "read of the pipe returned")
        let box = ResultBox()
        let locator = fx.locator()
        Thread.detachNewThread {
            do { _ = try LocalCopyReader.read(address: "local+plugin://docs-plugin@example-market/pipe",
                                              locator: locator, maxBytes: 200_000)
                 box.set(nil)
            } catch { box.set(error) }
            done.fulfill()
        }
        if XCTWaiter.wait(for: [done], timeout: 5) != .completed {
            XCTFail("reading a named pipe waited for a writer")
            let w = open(root + "/pipe", O_WRONLY | O_NONBLOCK)
            if w >= 0 { close(w) }
            _ = XCTWaiter.wait(for: [done], timeout: 5)
        }
        XCTAssertNotNil(box.error, "a named pipe must be refused")

        // a name whose first byte is `.` followed by a combining mark (one Swift Character)
        let dotted = ".\u{301}env"
        try fx.write(root + "/references/" + dotted, "TOKEN=x\n")
        XCTAssertThrowsError(try read("references/" + dotted))
        XCTAssertFalse(try read("references/").contains("env"))

        // not UTF-8
        FileManager.default.createFile(atPath: root + "/image.png", contents: Data([0x89, 0x50, 0xFF, 0xFE, 0x00]))
        XCTAssertThrowsError(try read("image.png")) { error in
            XCTAssertEqual(error as? LocalCopyError, .notUTF8("local+plugin://docs-plugin@example-market/image.png"))
        }
    }

    // spec-example: local-copy-source / path boundary cases
    func testCloneAddressesReadInsideTheClone() throws {
        try fx.clone(at: fx.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])
        let loc = fx.locator()
        XCTAssertEqual(try LocalCopyReader.read(address: "local+clone://example-org/private-tools/README.md",
                                                locator: loc, maxBytes: 200_000), "# clone\n")
        XCTAssertThrowsError(try LocalCopyReader.read(address: "local+clone://example-org/private-tools/../x",
                                                      locator: loc, maxBytes: 200_000))
        XCTAssertThrowsError(try LocalCopyReader.read(address: "local+clone://example-org/private-tools/.git/config",
                                                      locator: loc, maxBytes: 200_000))
    }

    // spec-example: local-copy-source / replaced between check and open
    func testReplacedBetweenCheckAndOpen() throws {
        let root = try readableCopy()
        try fx.write(fx.base + "/elsewhere/guide.md", "outside text\n")
        let address = "local+plugin://docs-plugin@example-market/references/guide.md"
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000,
                                                      afterResolving: { _ in
            try FileManager.default.moveItem(atPath: root + "/references", toPath: root + "/references-old")
            try FileManager.default.createSymbolicLink(atPath: root + "/references", withDestinationPath: self.fx.base + "/elsewhere")
        })) { error in
            XCTAssertEqual(error as? LocalCopyError, .outsideRoot(address))
        }
    }

    // spec-example: local-copy-source / truncated local content
    func testTruncatedLocalContent() throws {
        let root = try readableCopy()
        try fx.write(root + "/references/accents.md", "éééé")
        let text = try LocalCopyReader.read(address: "local+plugin://docs-plugin@example-market/references/accents.md",
                                            locator: fx.locator(), maxBytes: 5)
        XCTAssertEqual(text, TextSanitize.truncateUTF8("éééé", maxBytes: 5))
        XCTAssertTrue(text.hasPrefix("éé\n"), text)
        XCTAssertFalse(text.contains("ééé"), text)
        // the read itself stops at its limit
        try fx.write(fx.base + "/hundred.txt", String(repeating: "x", count: 100))
        let fd = open(fx.base + "/hundred.txt", O_RDONLY)
        defer { close(fd) }
        XCTAssertEqual(LocalPath.readAll(fd: fd, limit: 10)?.count, 10)
    }

    // spec-example: local-copy-source / address separators
    func testAddressSeparators() throws {
        _ = try readableCopy()
        try fx.clone(at: fx.home + "/code/private-tools", origin: "https://github.com/example-org/private-tools")
        try fx.cloneRoots(["~/code"])
        let loc = fx.locator()
        func read(_ a: String) throws -> String { try LocalCopyReader.read(address: a, locator: loc, maxBytes: 200_000) }
        XCTAssertTrue(try read("local+plugin://docs-plugin@example-market/").contains("README.md"))
        XCTAssertThrowsError(try read("local+plugin://docs-plugin@example-market")) { error in
            XCTAssertEqual(error as? LocalCopyError, .malformedAddress("local+plugin://docs-plugin@example-market"))
        }
        XCTAssertTrue(try read("local+clone://example-org/private-tools/").contains("README.md"))
        XCTAssertThrowsError(try read("local+clone://example-org/private-tools")) { error in
            XCTAssertEqual(error as? LocalCopyError, .malformedAddress("local+clone://example-org/private-tools"))
        }
    }

    // spec-example: local-copy-source / names with control characters
    func testNamesWithControlCharacters() throws {
        let root = try readableCopy()
        try fx.write(root + "/odd/a.md", "a")
        try fx.write(root + "/odd/b\nc.md", "b")
        XCTAssertEqual(try read("odd/"), "a.md\n(1 entry not listed: its name cannot be shown as written)")
        // a line or paragraph separator reads as a line break too
        try fx.write(root + "/odd/d\u{2028}e.md", "d")
        XCTAssertEqual(try read("odd/"), "a.md\n(2 entries not listed: their names cannot be shown as written)")
    }

    // spec-example: local-copy-source / names the sanitization would change
    func testNamesTheSanitizationWouldChange() throws {
        let root = try readableCopy()
        try fx.write(root + "/odd/a.md", "a")
        try fx.write(root + "/odd/b\u{202E}c.md", "b")
        XCTAssertEqual(try read("odd/"), "a.md\n(1 entry not listed: its name cannot be shown as written)")
    }

    // spec-example: local-copy-source / NUL before lookup
    func testNULBeforeLookup() {
        let address = "local+plugin://missing-plugin@example-market/a\u{0}"
        let locator = CountingLocator()
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: locator, maxBytes: 200_000)) { error in
            XCTAssertEqual(error as? LocalCopyError, .malformedAddress(address))
        }
        XCTAssertEqual(locator.lookups, 0)
    }

    // spec-example: local-copy-source / listing cut at whole names
    func testListingCutAtWholeNames() throws {
        let root = try readableCopy()
        try fx.write(root + "/cut/alpha.md", "a")
        try fx.write(root + "/cut/alphabet.md", "b")
        let text = try LocalCopyReader.read(address: "local+plugin://docs-plugin@example-market/cut/",
                                            locator: fx.locator(), maxBytes: 12)
        // every line before the truncation note is a whole name
        let parts = text.components(separatedBy: "\n\n")
        XCTAssertEqual(parts.first, "alpha.md", text)
        XCTAssertTrue(parts.last?.contains("truncated") ?? false, text)
    }

    // spec-example: local-copy-source / entries whose kind cannot be told
    func testEntriesWhoseKindCannotBeTold() throws {
        let root = try readableCopy()
        try fx.write(root + "/shut/a.md", "a")
        try FileManager.default.createDirectory(atPath: root + "/shut/sub", withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: root + "/shut")
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root + "/shut") }
        XCTAssertEqual(try read("shut/"), "(2 entries not listed: their names cannot be shown as written)")
    }

    // spec-example: local-copy-source / path bytes that are not UTF-8
    func testUndecodablePathsRefuseTheRequest() throws {
        _ = try readableCopy()
        let address = "local+plugin://docs-plugin@example-market/references/guide.md"
        let undecodable = { (_: String) -> String? in LocalPath.string(fromPathBytes: Array("/a".utf8) + [0xFF]) }
        // the real path of the target cannot be decoded
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000,
                                                      afterResolving: { _ in }, resolve: undecodable,
                                                      openedPath: LocalPath.path(ofOpenFile:))) { error in
            // a path that does not resolve is refused: not found, or outside when its lexical
            // form leaves the root (a temporary directory under /private/var standardizes to /var)
            let e = error as? LocalCopyError
            XCTAssertTrue(e == .notFound(address) || e == .outsideRoot(address), "\(error)")
        }
        // the path of the opened file cannot be decoded
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000,
                                                      afterResolving: { _ in }, resolve: LocalPath.real,
                                                      openedPath: { _ in LocalPath.string(fromPathBytes: [0x2F, 0xFF]) })) { error in
            XCTAssertEqual(error as? LocalCopyError, .outsideRoot(address))
        }
        // with both decoders as they are, the same request reads the file
        XCTAssertEqual(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000,
                                                afterResolving: { _ in }, resolve: LocalPath.real,
                                                openedPath: LocalPath.path(ofOpenFile:)), "guide text\n")
    }

    // spec-example: local-copy-source / listing in byte order
    func testListingInByteOrder() throws {
        let root = try readableCopy()
        XCTAssertEqual(mkdir(root + "/order", 0o755), 0)
        XCTAssertEqual(mkdir(root + "/order/a", 0o755), 0)
        for name in ["a.md", "\u{E4}a.md", "a\u{308}x.md"] {
            let fd = open(root + "/order/" + name, O_CREAT | O_WRONLY, 0o644)
            XCTAssertGreaterThanOrEqual(fd, 0)
            close(fd)
        }
        let text = try LocalCopyReader.read(address: "local+plugin://docs-plugin@example-market/order/",
                                            locator: fx.locator(), maxBytes: 200_000)
        // compared as bytes: as Swift strings the two orders could compare equal
        // `a.md` before `a/`: each name is sorted with its trailing `/`
        XCTAssertEqual(Array(text.utf8), Array("a.md\na/\na\u{308}x.md\n\u{E4}a.md".utf8))
    }

    // spec-example: local-copy-source / listing that fails partway
    func testListingThatFailsPartway() throws {
        let root = try readableCopy()
        try fx.write(root + "/references/b.md", "b")
        let address = "local+plugin://docs-plugin@example-market/references/"
        // entries are read as they are until one that the listing keeps (not `.` or `..`) is in,
        // then the next read fails: a listing already holding a name is still refused
        var listed = false
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000,
                                                      afterResolving: { _ in },
                                                      readEntry: { dir in
                                                          if listed { errno = EIO; return nil }   // a read error, not the end
                                                          guard let entry = readdir(dir) else { return nil }
                                                          var raw = entry.pointee.d_name
                                                          if withUnsafeBytes(of: &raw, { $0.first }) != UInt8(ascii: ".") { listed = true }
                                                          return entry
                                                      })) { error in
            XCTAssertEqual(error as? LocalCopyError, .notFound(address))
        }
        XCTAssertTrue(listed)
        // read as it is, the same directory lists its names
        XCTAssertEqual(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000),
                       "b.md\nguide.md\nlink-in\nlink-out")
    }

    // spec-example: local-copy-source / path bytes that are not UTF-8
    func testPathBytesThatAreNotUTF8() {
        XCTAssertNil(LocalPath.string(fromPathBytes: [0x2F, 0x61, 0xFF]))
        XCTAssertEqual(LocalPath.string(fromPathBytes: Array("/a".utf8)), "/a")
        // the C-string path every system call result goes through
        let raw: [CChar] = [0x2F, 0x61, CChar(bitPattern: 0xFF), 0]
        XCTAssertNil(raw.withUnsafeBufferPointer { LocalPath.string(fromCString: $0.baseAddress!) })
    }

    // spec-example: local-copy-source / plugin records location
    func testPluginRecordsLocation() throws {
        let git = FakeGit()
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h", "CLAUDE_CONFIG_DIR": "/c"]).claudeDir, "/c")
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h"]).claudeDir, "/h/.claude")
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h", "CLAUDE_CONFIG_DIR": ""]).claudeDir, "/h/.claude")
        XCTAssertNil(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h", "CLAUDE_CONFIG_DIR": "relative"]).claudeDir)
        // a relative value does not fall back to the records in the home directory
        try fx.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", #""./plugin""#, nil)])
        try fx.install("docs-plugin", "example-market", version: "0.3.0")
        try FileManager.default.createSymbolicLink(atPath: fx.home + "/.claude", withDestinationPath: fx.claudeDir)
        let target = repo("example-org/private-tools")
        let env = ["HOME": fx.home, "XDG_CONFIG_HOME": fx.home + "/no-config"]
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: env).copies(ofRepo: target).count, 1)
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: env.merging(["CLAUDE_CONFIG_DIR": "relative"]) { $1 })
                        .copies(ofRepo: target).count, 0)
    }

    /// The exit status of `git config -f <file> --get remote.origin.url` and the url it reads
    /// (nil when it reads none): 1 means the key is missing, 128 that git refused the file.
    private func gitConfigURL(_ file: String) throws -> (status: Int32, url: String?) {
        try gitConfig(["config", "-f", file, "--get", "remote.origin.url"])
    }

    /// `git <arguments>` with no user or system configuration: its exit status, and its output
    /// without the final line feed (nil unless it succeeded).
    private func gitConfig(_ arguments: [String]) throws -> (status: Int32, url: String?) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git"] + arguments
        p.environment = ["PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin",
                         "HOME": fx.home, "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        var bytes = [UInt8](out.fileHandleForReading.readDataToEndOfFile())
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return (p.terminationStatus, nil) }
        if bytes.last == 0x0A { bytes.removeLast() }
        return (0, String(decoding: bytes, as: UTF8.self))
    }

    // spec-example: local-copy-source / keys as git names them
    func testKeysAsGitNamesThem() throws {
        let cases: [(String, String)] = [
            ("[remote \"origin\"]", "remote.origin.url"),
            ("[remote.x \"origin\"]", "remote.x.origin.url"),
            ("[Remote.X \"Origin\"]", "remote.x.Origin.url"),
            ("[remote.Origin]", "remote.origin.url"),
            ("[remote.a.B]", "remote.a.b.url"),
        ]
        for (header, expected) in cases {
            let bytes = Array((header + "\n\turl = u\n").utf8)
            // joined back with dots, `remote.x` + `origin` and `remote` + `x.origin` read the same:
            // compare the parts, split as git splits a key (section up to the first dot, key after the last)
            let parts = (GitConfig.parse(bytes: bytes) ?? []).filter { !$0.key.isEmpty }
                .map { [$0.section, $0.subsection ?? "", $0.key] }
            let first = expected.firstIndex(of: ".")!, last = expected.lastIndex(of: ".")!
            let gitParts = [String(expected[..<first]),
                            first == last ? "" : String(expected[expected.index(after: first)..<last]),
                            String(expected[expected.index(after: last)...])]
            XCTAssertEqual(parts, [gitParts], header)
            let file = fx.home + "/key-case"
            try Data(bytes).write(to: URL(fileURLWithPath: file))
            XCTAssertEqual(try gitConfig(["config", "-f", file, "--name-only", "--list"]).url, expected, "git: " + header)
        }
    }

    // spec-example: local-copy-source / blanks as git reads them
    func testBlanksAsGitReadsThem() throws {
        let url = "https://github.com/example-org/private-tools"
        let cases: [(String, [UInt8], String?)] = [
            ("CR and a space at the end", Array("\turl = \(url)\r \n".utf8), url),
            ("CR at the start of the line", Array("\r\turl = \(url)\n".utf8), url),
            ("CR at the start of the value", Array("\turl =\r\(url)\n".utf8), url),
            ("form feed at the end", Array("\turl = \(url)\u{0C}\n".utf8), url + "\u{0C}"),
            ("CR after the key", Array("\turl\r= \(url)\n".utf8), nil),
        ]
        for (label, line, expected) in cases {
            let bytes = Array("[remote \"origin\"]\n".utf8) + line
            XCTAssertEqual(GitConfig.parse(bytes: bytes).flatMap(GitConfig.originURL), expected, label)
            let file = fx.home + "/blank-case"
            try Data(bytes).write(to: URL(fileURLWithPath: file))
            let git = try gitConfigURL(file)
            XCTAssertEqual(git.url, expected, "git: " + label)
            if expected == nil {
                // none read because the file is invalid, not because it has no url
                XCTAssertNil(GitConfig.parse(bytes: bytes), label)
                XCTAssertEqual(git.status, 128, "git: " + label)
            }
        }
    }

    // spec-example: local-copy-source / clone-roots location
    func testCloneRootsLocation() {
        let git = FakeGit()
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h", "XDG_CONFIG_HOME": "/x"]).cloneRootsFile,
                       "/x/livedocs/clone-roots")
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h"]).cloneRootsFile,
                       "/h/.config/livedocs/clone-roots")
        XCTAssertEqual(LocalCopyLocator.standard(git: git, environment: ["HOME": "/h", "XDG_CONFIG_HOME": "relative"]).cloneRootsFile,
                       "/h/.config/livedocs/clone-roots")
    }

    // spec-example: local-copy-source / listing limit
    func testDirectoryListingStopsAt500Names() throws {
        try fx.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", #""./plugin""#, nil)])
        let root = try fx.install("docs-plugin", "example-market", version: "0.3.0")
        try FileManager.default.createDirectory(atPath: root + "/many", withIntermediateDirectories: true)
        for i in 0..<501 { FileManager.default.createFile(atPath: root + String(format: "/many/f%03d.md", i), contents: nil) }
        let lines = try read("many/").split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 501)
        XCTAssertEqual(lines.first, "f000.md")
        XCTAssertEqual(lines[499], "f499.md")
        XCTAssertEqual(lines.last, "(1 more entries not listed)")
    }

    // spec-example: local-copy-source / directory listing
    func testDirectoryListing() throws {
        try fx.marketplace("example-market", repo: "example-org/private-tools", plugins: [("docs-plugin", #""./plugin""#, nil)])
        let root = try fx.install("docs-plugin", "example-market", version: "0.3.0")
        try fx.write(root + "/.claude-plugin/plugin.json", "{}")
        try fx.write(root + "/references/a.md", "a")
        try fx.write(root + "/skills/s/SKILL.md", "s")
        try FileManager.default.createSymbolicLink(atPath: root + "/docs-link", withDestinationPath: root + "/references")
        XCTAssertEqual(try read(""), "README.md\ndocs-link\nreferences/\nskills/")
    }

    // spec-example: local-copy-source / content is sanitized
    func testContentIsSanitized() throws {
        let root = try readableCopy()
        try fx.write(root + "/references/tricky.md", "before\u{1B}[31mred\u{1B}[0m and \u{202E}reversed after\n")
        let text = try read("references/tricky.md")
        XCTAssertFalse(text.contains("\u{1B}"))
        XCTAssertFalse(text.contains("\u{202E}"))
        XCTAssertTrue(text.contains("before"))
    }

    // spec-example: local-copy-source / plugin without a source repository
    func testPluginWithoutASourceRepository() throws {
        try fx.install("loose-plugin", "example-market", version: "0.1.0")   // no marketplace record
        let address = "local+plugin://loose-plugin@example-market/README.md"
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000)) { error in
            XCTAssertEqual(error as? LocalCopyError, .copyNotFound(address))
        }
    }

    // spec-example: local-copy-source / unknown copy
    func testUnknownCopy() throws {
        let address = "local+plugin://missing-plugin@example-market/README.md"
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000)) { error in
            XCTAssertEqual(error as? LocalCopyError, .copyNotFound(address))
            XCTAssertTrue((error as? LocalizedError)?.errorDescription?.contains(address) ?? false)
        }
    }
}

/// The outcome of a read on another thread.
final class ResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _error: Error?
    private var _set = false
    var error: Error? { lock.lock(); defer { lock.unlock() }; return _error }
    func set(_ e: Error?) { lock.lock(); _error = e; _set = true; lock.unlock() }
}

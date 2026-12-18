import XCTest
@testable import LiveDocsCore

/// A git reader that answers from fixed values — no process is run.
struct FakeGit: GitInfoReading {
    var head: String? = "abc1234"
    var behind: Int? = 0
    func head(of directory: String) -> String? { head }
    func commitsBehindUpstream(of directory: String) -> Int? { behind }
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
        base = (raw as NSString).resolvingSymlinksInPath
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

    func cloneRoots(_ lines: [String]) throws { try write(cloneRootsFile, lines.joined(separator: "\n") + "\n") }

    func locator(git: GitInfoReading = FakeGit()) -> LocalCopyLocator {
        LocalCopyLocator(claudeDir: claudeDir, cloneRootsFile: cloneRootsFile, home: home, git: git)
    }
}

final class LocalCopyTests: XCTestCase {
    var fx: LocalCopyFixture!

    override func setUpWithError() throws { fx = try LocalCopyFixture() }
    override func tearDown() { fx.remove() }

    private func repo(_ s: String) -> RepoID { RepoID(parsing: s)! }

    // spec-example: local-copy-source / identity comparisons
    func testIdentityComparisons() throws {
        try fx.marketplace("market-a", repo: "example-org/private-tools", plugins: [("p1", #""./plugin""#, nil)])
        try fx.install("p1", "market-a", version: "0.1.0")
        try fx.marketplace("market-b", repo: "example-org/market",
                           plugins: [("p2", #"{"source": "github", "repo": "example-org/docs-repo"}"#, nil)])
        try fx.install("p2", "market-b", version: "0.2.0")
        let loc = fx.locator()

        XCTAssertEqual(loc.copies(ofRepo: repo("example-org/private-tools")).map(\.copy), ["p1@market-a"])
        XCTAssertEqual(loc.copies(ofRepo: repo("Example-Org/Private-Tools")).map(\.copy), ["p1@market-a"])
        XCTAssertEqual(loc.copies(ofRepo: repo("example-org/private-tools-extra")).map(\.copy), [])
        XCTAssertEqual(loc.copies(ofRepo: repo("example-org/private")).map(\.copy), [])
        XCTAssertEqual(loc.copies(ofRepo: repo("example-org/docs-repo")).map(\.copy), ["p2@market-b"])
        XCTAssertEqual(loc.copies(ofRepo: repo("example-org/market")).map(\.copy), [])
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
        // relative path ignored
        try fx.cloneRoots(["relative/dir", "code"])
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
        XCTAssertThrowsError(try read("../other-plugin/secret.md"))
        XCTAssertThrowsError(try read("references/link-out")) { error in
            XCTAssertEqual(error as? LocalCopyError,
                           .outsideRoot("local+plugin://docs-plugin@example-market/references/link-out"))
        }
        XCTAssertEqual(try read("references/link-in"), "guide text\n")
        XCTAssertThrowsError(try read("/etc/hosts"))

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

    // spec-example: local-copy-source / directory listing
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
        XCTAssertEqual(try read(""), "README.md\nreferences/\nskills/")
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

    // spec-example: local-copy-source / unknown copy
    func testUnknownCopy() throws {
        let address = "local+plugin://missing-plugin@example-market/README.md"
        XCTAssertThrowsError(try LocalCopyReader.read(address: address, locator: fx.locator(), maxBytes: 200_000)) { error in
            XCTAssertEqual(error as? LocalCopyError, .copyNotFound(address))
            XCTAssertTrue((error as? LocalizedError)?.errorDescription?.contains(address) ?? false)
        }
    }
}

import XCTest
@testable import CheLiveDocsMCP
import LiveDocsCore

/// `ProcessGitInfo` against real git repositories: a bare `origin` and clones of it,
/// built in a temporary directory with the user's git configuration switched off.
final class GitInfoTests: XCTestCase {
    private var base = ""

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

    /// A real clone of a bare `origin` holding one commit, with a second commit made in the
    /// clone itself, so that the commit `HEAD` names is a loose object of the clone only.
    private func cloneWithLocalCommit(_ name: String) -> String {
        let origin = base + "/\(name)-origin.git", work = base + "/\(name)-work", clone = base + "/" + name
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, clone])
        commit(clone, "b.txt")
        return clone
    }

    // spec-example: local-copy-source / missing commit
    func testMissingCommit() throws {
        let repoDir = cloneWithLocalCommit("broken")
        let head = git(["rev-parse", "HEAD"], in: repoDir).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(ProcessGitInfo().head(of: repoDir), head)
        // remove the loose object of the commit HEAD names
        let object = repoDir + "/.git/objects/" + head.prefix(2) + "/" + head.dropFirst(2)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: object)
        try FileManager.default.removeItem(atPath: object)
        XCTAssertNil(ProcessGitInfo().head(of: repoDir))
    }

    // spec-example: local-copy-source / replaced commit
    func testReplacedCommit() throws {
        let repoDir = cloneWithLocalCommit("replaced")
        let first = git(["rev-parse", "HEAD"], in: repoDir).trimmingCharacters(in: .whitespacesAndNewlines)
        commit(repoDir, "c.txt")
        let head = git(["rev-parse", "HEAD"], in: repoDir).trimmingCharacters(in: .whitespacesAndNewlines)
        git(["replace", head, first], in: repoDir)
        let object = repoDir + "/.git/objects/" + head.prefix(2) + "/" + head.dropFirst(2)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: object)
        try FileManager.default.removeItem(atPath: object)
        XCTAssertNil(ProcessGitInfo().head(of: repoDir))
    }

    // spec-example: local-copy-source / user and system git configuration
    func testUserAndSystemGitConfiguration() throws {
        let repoDir = cloneWithLocalCommit("isolated")
        let head = git(["rev-parse", "HEAD"], in: repoDir).trimmingCharacters(in: .whitespacesAndNewlines)
        // a configuration git refuses to read: any git that reads it fails
        let home = base + "/home", bad = base + "/bad.gitconfig"
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        try "[core\n\tbroken\n".write(toFile: home + "/.gitconfig", atomically: true, encoding: .utf8)
        try "[core\n\tbroken\n".write(toFile: bad, atomically: true, encoding: .utf8)
        let saved = ProcessInfo.processInfo.environment["HOME"]
        setenv("HOME", home, 1); setenv("GIT_CONFIG_GLOBAL", bad, 1); setenv("GIT_CONFIG_SYSTEM", bad, 1)
        defer {
            if let saved { setenv("HOME", saved, 1) } else { unsetenv("HOME") }
            unsetenv("GIT_CONFIG_GLOBAL"); unsetenv("GIT_CONFIG_SYSTEM")
        }
        let env = ProcessGitInfo.environment(for: repoDir)
        XCTAssertEqual(env["GIT_CONFIG_NOSYSTEM"], "1")
        XCTAssertEqual(env["GIT_CONFIG_GLOBAL"], "/dev/null")
        XCTAssertNil(env["GIT_CONFIG_SYSTEM"])
        XCTAssertEqual(env["HOME"], home)
        XCTAssertEqual(ProcessGitInfo().head(of: repoDir), head)
    }

    // spec-example: local-copy-source / upstream kinds
    func testUpstreamOfABranchEndingInABlank() {
        let origin = base + "/nb-origin.git", work = base + "/nb-work", behind = base + "/nb-behind"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, behind])
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: behind)
        // a branch whose name ends in U+00A0, and no branch named `feature`
        git(["checkout", "-q", "-b", "feature\u{A0}"], in: behind)
        git(["branch", "-q", "--set-upstream-to=origin/main"], in: behind)
        XCTAssertEqual(ProcessGitInfo().commitsBehindUpstream(of: behind), 2)
    }

    // spec-example: local-copy-source / upstream kinds
    func testUpstreamOfABranchNamedInBytes() throws {
        let origin = base + "/nu-origin.git", work = base + "/nu-work", behind = base + "/nu-behind"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, behind])
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: behind)
        let sha = git(["rev-parse", "HEAD"], in: behind).trimmingCharacters(in: .whitespacesAndNewlines)
        // a branch whose name holds the byte 0xFF: a file system that keeps names as UTF-8 cannot
        // hold it as a loose ref, so it is recorded in packed-refs only (with no `sorted` trait)
        let gitDir = behind + "/.git", name = Array("refs/heads/feat".utf8) + [0xFF]
        let existing = (try? String(contentsOfFile: gitDir + "/packed-refs", encoding: .utf8)) ?? ""
        let kept = existing.split(separator: "\n").filter { !$0.hasPrefix("#") }.map { $0 + "\n" }.joined()
        let packed = Array("# pack-refs with: peeled fully-peeled \n".utf8) + Array(kept.utf8)
            + Array("\(sha) ".utf8) + name + [0x0A]
        try Data(packed).write(to: URL(fileURLWithPath: gitDir + "/packed-refs"))
        try Data(Array("ref: ".utf8) + name + [0x0A]).write(to: URL(fileURLWithPath: gitDir + "/HEAD"))
        let config = try Data(contentsOf: URL(fileURLWithPath: gitDir + "/config"))
        try (config + Data(Array("[branch \"feat".utf8) + [0xFF] + Array("\"]\n\tremote = origin\n\tmerge = refs/heads/main\n".utf8)))
            .write(to: URL(fileURLWithPath: gitDir + "/config"))
        XCTAssertEqual(ProcessGitInfo().commitsBehindUpstream(of: behind), 2)
    }

    private func rev(_ dir: String, _ name: String = "HEAD") -> String {
        git(["rev-parse", name], in: dir).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // spec-example: local-copy-source / upstream kinds
    func testUpstreamNamedWithACombiningMark() {
        let origin = base + "/cm-origin.git", work = base + "/cm-work", behind = base + "/cm-behind", name = "\u{301}x"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "origin", "HEAD:refs/heads/main", "HEAD:refs/heads/" + name], in: work)
        git(["clone", "-q", origin, behind])
        git(["checkout", "-q", "-b", "local", "--track", "origin/" + name], in: behind)
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "HEAD:refs/heads/" + name], in: work)
        git(["fetch", "-q"], in: behind)
        XCTAssertEqual(ProcessGitInfo().commitsBehindUpstream(of: behind), 2)
    }

    // spec-example: local-copy-source / what HEAD names
    func testWhatHeadNames() {
        let onBranch = cloneWithLocalCommit("head-branch")
        XCTAssertEqual(ProcessGitInfo().head(of: onBranch), rev(onBranch))

        let detached = cloneWithLocalCommit("head-detached")
        let second = rev(detached), first = rev(detached, "HEAD~1")
        git(["update-ref", "refs/tags/HEAD", second], in: detached)
        git(["checkout", "-q", "--detach", first], in: detached)
        XCTAssertEqual(ProcessGitInfo().head(of: detached), first)

        // `HEAD^{commit}` falls back to the tag when the branch has no commit
        let unborn = cloneWithLocalCommit("head-unborn")
        git(["update-ref", "refs/tags/HEAD", rev(unborn)], in: unborn)
        git(["checkout", "-q", "--orphan", "fresh"], in: unborn)
        XCTAssertNil(ProcessGitInfo().head(of: unborn))
    }

    /// The fenced command of the look-up skill that holds `marker`, with each placeholder written once.
    private func skillCommand(holding marker: String, placeholders: [String]) throws -> String {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let skill = try String(contentsOf: packageRoot.appendingPathComponent("plugins/livedocs/skills/look-up/SKILL.md"), encoding: .utf8)
        let block = try XCTUnwrap(skill.components(separatedBy: "```sh\n").dropFirst()
            .compactMap { $0.components(separatedBy: "```").first }.first { $0.contains(marker) }, "the skill gives no command with \(marker)")
        for placeholder in placeholders {
            XCTAssertEqual(block.components(separatedBy: "'\(placeholder)'").count, 2, "\(placeholder) is written once: \(block)")
        }
        return block
    }

    /// Run `script` in `shell`: its exit status and output.
    private func runShell(_ shell: String, _ script: String, _ env: [String: String]) throws -> (status: Int32, output: String) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: shell)
        p.arguments = (shell.hasSuffix("zsh") ? ["-f"] : []) + ["-c", script]   // -f: no startup file resets PATH
        p.environment = env
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, text)
    }

    // spec-example: local-copy-source / update command acts on the named clone
    func testUpdateCommandActsOnTheNamedClone() throws {
        let ask = try skillCommand(holding: "( cd '<local.copy>' && command ls -di .git )", placeholders: ["<local.copy>"])
        let command = try skillCommand(holding: "--local-env-vars", placeholders: ["<local.copy>", "<git-dir-id>", "<local.version>"])
        let fm = FileManager.default
        // one origin and a clone one commit behind it; every case works on copies of that clone
        let origin = base + "/origin.git", work = base + "/work", clone = base + "/clone", foreign = base + "/foreign"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, clone])
        commit(work, "b.txt")
        git(["push", "-q", "origin", "main"], in: work)
        let before = rev(clone), tip = rev(work)
        // another repository, also behind an origin of its own
        let foreignOrigin = base + "/foreign.git", foreignWork = base + "/foreign-work"
        git(["init", "-q", "--bare", foreignOrigin])
        git(["clone", "-q", foreignOrigin, foreignWork])
        commit(foreignWork, "x.txt")
        git(["push", "-q", "-u", "origin", "main"], in: foreignWork)
        git(["clone", "-q", foreignOrigin, foreign])
        commit(foreignWork, "y.txt")
        git(["push", "-q", "origin", "main"], in: foreignWork)
        let foreignBefore = rev(foreign)
        // a fork one commit ahead, and a clone of it at the commit `clone` is at
        let fork = base + "/fork.git", forkWork = base + "/fork-work", forked = base + "/forked"
        git(["clone", "-q", "--bare", clone, fork])
        git(["clone", "-q", fork, forked]); git(["clone", "-q", fork, forkWork])
        commit(forkWork, "fork.txt")
        git(["push", "-q", "origin", "main"], in: forkWork)
        XCTAssertEqual(rev(forked), before)
        // a clone one commit behind, with a submodule that commit moves
        let file = ["-c", "protocol.file.allow=always"], subOrigin = base + "/sub-origin", super_ = base + "/super.git"
        let superWork = base + "/super-work", withSub = base + "/with-sub"
        git(["init", "-q", subOrigin]); commit(subOrigin, "f")
        git(["init", "-q", "--bare", super_]); git(["clone", "-q", super_, superWork])
        git(file + ["submodule", "--quiet", "add", subOrigin, "sub"], in: superWork)
        git(["commit", "-q", "-m", "a"], in: superWork)
        git(["push", "-q", "-u", "origin", "main"], in: superWork)
        git(file + ["clone", "-q", "--recurse-submodules", super_, withSub])
        git(["config", "submodule.recurse", "true"], in: withSub)
        try "second".write(toFile: subOrigin + "/f", atomically: true, encoding: .utf8)
        git(["commit", "-q", "-am", "b"], in: subOrigin)
        git(file + ["pull", "-q", "origin", "main"], in: superWork + "/sub")
        git(["commit", "-q", "-am", "b"], in: superWork)
        git(["push", "-q", "origin", "main"], in: superWork)
        try "local change".write(toFile: withSub + "/sub/f", atomically: true, encoding: .utf8)
        let subBefore = rev(withSub), subTip = rev(superWork)
        // a git that cannot list its variables and is the real one otherwise
        // (it fails, or it succeeds and prints nothing)
        let fakeBin = base + "/bin", realGit = ProcessRunner.resolveExecutable("git")!
        for (name, status) in [("noList", 1), ("emptyList", 0)] {
            try fm.createDirectory(atPath: fakeBin + name, withIntermediateDirectories: true)
            try "#!/bin/sh\n[ \"$2\" = --local-env-vars ] && exit \(status)\nexec '\(realGit)' \"$@\"\n"
                .write(toFile: fakeBin + name + "/git", atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeBin + name + "/git")
        }

        enum Case: String, CaseIterable { case plain, subdirectory, link, replaced, sameCommit, headMoved, readonly, noList, emptyList, diverged, submodule }
        for shell in ["/bin/bash", "/bin/zsh"] {
            for c in Case.allCases {
                let label = "\(shell) \(c.rawValue)", dir = base + "/" + (shell as NSString).lastPathComponent + "-" + c.rawValue
                let named = dir + "/it's named", other = dir + "/other"
                try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
                try fm.copyItem(atPath: c == .submodule ? withSub : clone, toPath: named)
                try fm.copyItem(atPath: clone, toPath: other)
                var given = named, version = c == .submodule ? subBefore : before, prefix = ""
                var env = ProcessInfo.processInfo.environment
                env["GIT_CONFIG_GLOBAL"] = "/dev/null"; env["GIT_CONFIG_NOSYSTEM"] = "1"
                env["GIT_DIR"] = other + "/.git"; env["GIT_WORK_TREE"] = other; env["GIT_INDEX_FILE"] = other + "/.git/index"
                switch c {
                case .plain, .submodule: break
                case .replaced, .sameCommit: break   // after the user was asked, below
                case .headMoved:
                    commit(named, "local.txt")
                    version = rev(named)
                case .subdirectory:
                    given = named + "/sub"
                    try fm.createDirectory(atPath: given, withIntermediateDirectories: true)
                case .link:
                    given = dir + "/link"
                    try fm.createSymbolicLink(atPath: given, withDestinationPath: named)
                case .readonly: prefix = "readonly GIT_DIR; "
                case .noList, .emptyList:
                    // only `GIT_DIR` is left, which the check of the work tree's top cannot see
                    env["PATH"] = fakeBin + c.rawValue + ":" + (env["PATH"] ?? "/usr/bin:/bin")
                    env["GIT_WORK_TREE"] = nil; env["GIT_INDEX_FILE"] = nil
                case .diverged:
                    commit(named, "local.txt")
                    version = rev(named)
                }
                let quoted = { (path: String) in path.replacingOccurrences(of: "'", with: "'\\''") }
                // what the skill reads before it asks; then the folder may change hands
                let asked = try runShell(shell, ask.replacingOccurrences(of: "<local.copy>", with: quoted(named)), env)
                XCTAssertEqual(asked.status, 0, label)
                if c == .headMoved { git(["reset", "-q", "--hard", before], in: named) }   // it could fast-forward now
                if c == .replaced || c == .sameCommit {
                    try fm.removeItem(atPath: named)
                    try fm.copyItem(atPath: c == .replaced ? foreign : forked, toPath: named)
                    if c == .replaced { version = foreignBefore }   // only the directory's number differs
                }
                let refBefore = rev(named, "origin/main")
                let updated = try runShell(shell, prefix + command
                    .replacingOccurrences(of: "<local.copy>", with: quoted(given))
                    .replacingOccurrences(of: "<git-dir-id>", with: asked.output.trimmingCharacters(in: .newlines))
                    .replacingOccurrences(of: "<local.version>", with: version), env)
                XCTAssertEqual(updated.status == 0, c == .plain || c == .submodule, label)
                XCTAssertEqual(rev(named), c == .plain ? tip : c == .submodule ? subTip : c == .headMoved ? before : version, label)
                if c == .submodule {
                    XCTAssertEqual(try String(contentsOfFile: named + "/sub/f", encoding: .utf8), "local change", label)
                } else {
                    XCTAssertEqual(git(["status", "--porcelain"], in: named), "", label)
                    // the fetch inside the pull stays when the pull cannot fast-forward; nothing refused earlier fetches
                    XCTAssertEqual(rev(named, "origin/main"), c == .plain || c == .diverged ? tip : refBefore, label)
                }
                XCTAssertEqual(rev(other), before, label)
                XCTAssertEqual(rev(other, "origin/main"), before, label)
                XCTAssertEqual(git(["status", "--porcelain"], in: other), "", label)
            }
        }
    }

    // spec-example: local-copy-source / settings that are none of these
    func testSettingsThatAreNoneOfTheseInARealClone() throws {
        let clone = cloneWithLocalCommit("settings"), head = rev(clone), roots = base + "/clone-roots"
        git(["remote", "set-url", "origin", "https://github.com/example-org/private-tools"], in: clone)
        for (i, extra) in ["[extensions \"tools\"]\n\tworktreeConfig = true\n",
                           "[extensions \"tools\"]\n\tpartialClone = origin\n",
                           "[remote]\n\tpromisor = true\n",
                           "[include \"x\"]\n\tpath = ../shared.config\n",
                           "[includeIf]\n\tpath = ../shared.config\n"].enumerated() {
            let dir = base + "/settings-\(i)/private-tools"
            try FileManager.default.createDirectory(atPath: base + "/settings-\(i)", withIntermediateDirectories: true)
            try FileManager.default.copyItem(atPath: clone, toPath: dir)
            let config = try String(contentsOfFile: dir + "/.git/config", encoding: .utf8)
            try (config + extra).write(toFile: dir + "/.git/config", atomically: true, encoding: .utf8)
            try (dir + "\n").write(toFile: roots, atomically: true, encoding: .utf8)
            let locator = LocalCopyLocator(claudeDir: nil, cloneRootsFile: roots, home: base + "/no-home", git: ProcessGitInfo())
            XCTAssertEqual(locator.clone(ofRepo: RepoID(parsing: "example-org/private-tools")!)?.version, head, extra)
        }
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

    // spec-example: local-copy-source / inherited git variables
    func testInheritedGitVariables() throws {
        let origin = base + "/origin.git", work = base + "/work", behind = base + "/behind"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, behind])
        commit(work, "b.txt"); commit(work, "c.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: behind)
        // a graft that would cut origin/main from its parents, and a shallow file
        let tip = git(["rev-parse", "origin/main"], in: behind).trimmingCharacters(in: .whitespacesAndNewlines)
        try (tip + "\n").write(toFile: base + "/grafts", atomically: true, encoding: .utf8)
        try (tip + "\n").write(toFile: base + "/shallow", atomically: true, encoding: .utf8)
        setenv("GIT_GRAFT_FILE", base + "/grafts", 1); setenv("GIT_SHALLOW_FILE", base + "/shallow", 1)
        defer { unsetenv("GIT_GRAFT_FILE"); unsetenv("GIT_SHALLOW_FILE") }
        let env = ProcessGitInfo.environment(for: behind)
        XCTAssertNil(env["GIT_GRAFT_FILE"]); XCTAssertNil(env["GIT_SHALLOW_FILE"])
        XCTAssertEqual(ProcessGitInfo().commitsBehindUpstream(of: behind), 2)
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
        // a branch of the remote `other` whose fetch maps it under refs/remotes/origin/
        git(["remote", "add", "other", origin], in: fresh)
        git(["config", "remote.other.fetch", "+refs/heads/*:refs/remotes/origin/other-*"], in: fresh)
        git(["fetch", "-q", "other"], in: fresh)
        git(["checkout", "-q", "-b", "viaother"], in: fresh)
        git(["config", "branch.viaother.remote", "other"], in: fresh)
        git(["config", "branch.viaother.merge", "refs/heads/main"], in: fresh)
        XCTAssertEqual(git(["rev-parse", "--symbolic-full-name", "@{upstream}"], in: fresh)
            .trimmingCharacters(in: .whitespacesAndNewlines), "refs/remotes/origin/other-main")
        XCTAssertNil(info.commitsBehindUpstream(of: fresh))
        // no upstream
        git(["checkout", "-q", "-b", "lonely"], in: fresh)
        XCTAssertNil(info.commitsBehindUpstream(of: fresh))
        // the version is the commit HEAD names
        XCTAssertEqual(info.head(of: behind), git(["rev-parse", "HEAD"], in: behind).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

import XCTest
@testable import CheLiveDocsMCP
import LiveDocsCore

/// `ProcessGitInfo` against real git repositories: a bare `origin` and clones of it,
/// built in a temporary directory with the user's git configuration switched off.
final class GitInfoTests: GitTestCase {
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
        XCTAssertEqual(ProcessGitInfo().upstream(of: behind)?.ahead, 2)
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
        XCTAssertEqual(ProcessGitInfo().upstream(of: behind)?.ahead, 2)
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
        XCTAssertEqual(ProcessGitInfo().upstream(of: behind)?.ahead, 2)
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
        XCTAssertEqual(ProcessGitInfo().upstream(of: outer)?.ahead, 2)
        try FileManager.default.createDirectory(atPath: inner + "/.git", withIntermediateDirectories: true)
        let info = ProcessGitInfo()
        XCTAssertNil(info.head(of: inner))
        XCTAssertNil(info.upstream(of: inner)?.ahead)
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
        XCTAssertEqual(ProcessGitInfo().upstream(of: behind)?.ahead, 2)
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
        XCTAssertEqual(info.upstream(of: behind)?.ahead, 2)
        XCTAssertEqual(info.upstream(of: behind)?.commit, rev(behind, "origin/main"))
        // origin/main, with nothing new
        XCTAssertEqual(info.upstream(of: fresh)?.ahead, 0)
        // the local branch main as the upstream
        git(["checkout", "-q", "-b", "feature"], in: fresh)
        git(["branch", "-q", "--set-upstream-to=main"], in: fresh)
        XCTAssertNil(info.upstream(of: fresh)?.ahead)
        // a branch of the remote `other` whose fetch maps it under refs/remotes/origin/
        git(["remote", "add", "other", origin], in: fresh)
        git(["config", "remote.other.fetch", "+refs/heads/*:refs/remotes/origin/other-*"], in: fresh)
        git(["fetch", "-q", "other"], in: fresh)
        git(["checkout", "-q", "-b", "viaother"], in: fresh)
        git(["config", "branch.viaother.remote", "other"], in: fresh)
        git(["config", "branch.viaother.merge", "refs/heads/main"], in: fresh)
        XCTAssertEqual(git(["rev-parse", "--symbolic-full-name", "@{upstream}"], in: fresh)
            .trimmingCharacters(in: .whitespacesAndNewlines), "refs/remotes/origin/other-main")
        XCTAssertNil(info.upstream(of: fresh)?.ahead)
        // no upstream
        git(["checkout", "-q", "-b", "lonely"], in: fresh)
        XCTAssertNil(info.upstream(of: fresh)?.ahead)
        // the version is the commit HEAD names
        XCTAssertEqual(info.head(of: behind), git(["rev-parse", "HEAD"], in: behind).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

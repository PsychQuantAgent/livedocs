import Foundation
import LiveDocsCore

/// Read-only git facts for a local clone (#64), from data of the clone itself: git is
/// pointed at the clone's own `.git` (no search in parent directories), and runs
/// without the user's global or system configuration, without fetching missing objects
/// (`GIT_NO_LAZY_FETCH`), without hooks or a file-system monitor, and without taking
/// optional locks, with nothing else from this process's environment. The locator runs
/// no git at all for a clone whose data may not all be its own (see `LocalCopyLocator`).
struct ProcessGitInfo: GitInfoReading {
    func head(of directory: String) -> String? {
        let commit: String?
        if let branch = git(directory, ["symbolic-ref", "-q", "HEAD"]), !branch.isEmpty {
            // on a branch: its commit, found by the `%(HEAD)` marker. The revision `HEAD` falls
            // back to a tag named HEAD while the branch has no commit yet
            commit = checkedOutBranch(of: directory, "%(objectname)")
        } else {
            commit = git(directory, ["rev-parse", "--verify", "--quiet", "HEAD^{commit}"])   // detached
        }
        // the commit object must exist, not only a ref naming it
        guard let commit, !commit.isEmpty, git(directory, ["cat-file", "-e", commit + "^{commit}"]) != nil else { return nil }
        return commit
    }

    /// `field` (a `for-each-ref` format) of the checked-out branch, or nil when no branch is
    /// marked as checked out. The branch's name, which need not be UTF-8, never goes back to
    /// git as an argument.
    private func checkedOutBranch(of directory: String, _ field: String) -> String? {
        guard let heads = git(directory, ["for-each-ref", "--format=%(HEAD)" + field, "refs/heads/"]) else { return nil }
        let marked = heads.split(separator: "\n").filter { $0.hasPrefix("*") }
        return marked.count == 1 ? String(marked[0].dropFirst()) : nil
    }

    /// The upstream's commit and how many commits it has that `HEAD` lacks, as of the last fetch — only when the
    /// upstream of the checked-out branch belongs to the remote `origin` (its remote is
    /// `origin` and its ref is under `refs/remotes/origin/`); anything else is unknown (nil).
    func upstream(of directory: String) -> UpstreamState? {
        guard let branch = git(directory, ["symbolic-ref", "-q", "HEAD"]), !branch.isEmpty,
              checkedOutBranch(of: directory, "%(upstream:remotename)") == "origin",
              let upstream = git(directory, ["rev-parse", "--symbolic-full-name", "@{upstream}"]),
              // by bytes: a branch name may start with a combining mark, which as text joins the `/`
              upstream.utf8.starts(with: "refs/remotes/origin/".utf8),
              let commit = git(directory, ["rev-parse", "--verify", "--quiet", "@{upstream}^{commit}"]),
              let ahead = git(directory, ["rev-list", "--count", "HEAD.." + commit]).flatMap({ Int($0) }) else { return nil }
        return UpstreamState(commit: commit, ahead: ahead)
    }

    /// The whole environment git gets: `PATH`, `HOME`, `TMPDIR` and the locale from this
    /// process, and the variables set here. Nothing else is inherited, so no `GIT_*`
    /// variable of the caller (a graft or shallow file, another config) reaches git.
    /// `GIT_DIR` and `GIT_WORK_TREE` name the clone itself, so git never looks for a
    /// repository in a parent directory.
    static func environment(for directory: String,
                            _ base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base.filter { key, _ in ["PATH", "HOME", "TMPDIR", "LANG"].contains(key) || key.hasPrefix("LC_") }
        env["GIT_DIR"] = directory + "/.git"
        env["GIT_WORK_TREE"] = directory
        env["GIT_CONFIG_NOSYSTEM"] = "1"
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"
        env["GIT_NO_LAZY_FETCH"] = "1"
        env["GIT_NO_REPLACE_OBJECTS"] = "1"   // the commit HEAD names, not a replacement for it
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_OPTIONAL_LOCKS"] = "0"
        return env
    }

    private func git(_ directory: String, _ arguments: [String]) -> String? {
        guard let exe = ProcessRunner.resolveExecutable("git") else { return nil }
        let args = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C", directory] + arguments
        let r = ProcessRunner.run(executable: exe, arguments: args, timeout: 5, environment: Self.environment(for: directory))
        guard r.launched, !r.timedOut, r.exitCode == 0 else { return nil }
        // only the line feed git ends its output with: a ref name may end in a character
        // Unicode counts as a blank (U+00A0), which trimming whitespace would cut off
        var out = r.stdout
        if out.unicodeScalars.last == "\n" { out.unicodeScalars.removeLast() }
        return out
    }
}

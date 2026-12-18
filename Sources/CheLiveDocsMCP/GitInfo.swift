import Foundation
import LiveDocsCore

/// Read-only git facts for a local clone (#64), from data of the clone itself: git is
/// pointed at the clone's own `.git` (no search in parent directories), and runs
/// without the user's global or system configuration, without fetching missing objects
/// (`GIT_NO_LAZY_FETCH`), without hooks or a file-system monitor, and without taking
/// optional locks. The locator runs no git at all for a partial clone, nor for a clone
/// whose config includes other files or whose object store lists alternates.
struct ProcessGitInfo: GitInfoReading {
    func head(of directory: String) -> String? {
        guard let out = git(directory, ["rev-parse", "HEAD"]) else { return nil }
        return out.isEmpty ? nil : out
    }

    /// Commits the upstream has that `HEAD` lacks, as of the last fetch — only when the
    /// upstream is a remote-tracking branch of `origin`; anything else is unknown (nil).
    func commitsBehindUpstream(of directory: String) -> Int? {
        guard let upstream = git(directory, ["rev-parse", "--symbolic-full-name", "@{upstream}"]),
              upstream.hasPrefix("refs/remotes/origin/") else { return nil }
        return git(directory, ["rev-list", "--count", "HEAD..@{upstream}"]).flatMap { Int($0) }
    }

    /// Variables that would point git at another repository or another configuration.
    static let clearedVariables = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
                                   "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_COMMON_DIR", "GIT_NAMESPACE",
                                   "GIT_CEILING_DIRECTORIES", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS",
                                   "GIT_CONFIG_COUNT", "GIT_CONFIG_SYSTEM", "GIT_REPLACE_REF_BASE"]

    /// `GIT_DIR` and `GIT_WORK_TREE` name the clone itself, so git never looks for a
    /// repository in a parent directory.
    static func environment(for directory: String,
                            _ base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base
        for key in clearedVariables { env[key] = nil }
        env["GIT_DIR"] = directory + "/.git"
        env["GIT_WORK_TREE"] = directory
        env["GIT_CONFIG_NOSYSTEM"] = "1"
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"
        env["GIT_NO_LAZY_FETCH"] = "1"
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_OPTIONAL_LOCKS"] = "0"
        return env
    }

    private func git(_ directory: String, _ arguments: [String]) -> String? {
        guard let exe = ProcessRunner.resolveExecutable("git") else { return nil }
        let args = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-C", directory] + arguments
        let r = ProcessRunner.run(executable: exe, arguments: args, timeout: 5, environment: Self.environment(for: directory))
        guard r.launched, !r.timedOut, r.exitCode == 0 else { return nil }
        return r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

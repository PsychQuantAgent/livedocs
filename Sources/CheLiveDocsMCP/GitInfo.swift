import Foundation
import LiveDocsCore

/// Read-only git facts for a local clone (#64): only `git rev-parse HEAD` and
/// `git rev-list --count HEAD..@{upstream}`, which read what the last fetch left
/// behind. Nothing is fetched, nothing is written.
struct ProcessGitInfo: GitInfoReading {
    func head(of directory: String) -> String? {
        guard let out = git(["-C", directory, "rev-parse", "HEAD"]) else { return nil }
        return out.isEmpty ? nil : out
    }

    func commitsBehindUpstream(of directory: String) -> Int? {
        git(["-C", directory, "rev-list", "--count", "HEAD..@{upstream}"]).flatMap { Int($0) }
    }

    private func git(_ arguments: [String]) -> String? {
        guard let exe = ProcessRunner.resolveExecutable("git") else { return nil }
        let r = ProcessRunner.run(executable: exe, arguments: arguments, timeout: 5)
        guard r.launched, !r.timedOut, r.exitCode == 0 else { return nil }
        return r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

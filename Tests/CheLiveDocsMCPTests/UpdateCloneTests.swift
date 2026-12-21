import XCTest

/// The look-up skill's `update-clone.sh`, run on real clones. Each case works on copies of one
/// clone at commit `from`, whose last fetch brought commit `to`, while the environment names
/// another clone (`other`), which must stay as it is.
final class UpdateCloneTests: GitTestCase {
    private var clone = "", from = "", to = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        let origin = base + "/origin.git", work = base + "/work"
        clone = base + "/clone"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        commit(work, "a.txt")
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, clone])
        commit(work, "b.txt")
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: clone)
        from = rev(clone); to = rev(work)
        try FileManager.default.createDirectory(atPath: base + "/user", withIntermediateDirectories: true)
    }

    /// Run the script with the environment pointing git at `other`.
    private func script(_ arguments: [String], other: String) throws -> (status: Int32, output: String) {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [packageRoot.appendingPathComponent("plugins/livedocs/skills/look-up/scripts/update-clone.sh").path] + arguments
        p.environment = ["PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin", "HOME": base + "/user",
                         "GIT_DIR": other + "/.git", "GIT_WORK_TREE": other, "GIT_INDEX_FILE": other + "/.git/index"]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, text.trimmingCharacters(in: .newlines))
    }

    /// What a refused update must leave as it was.
    private func snapshot(_ dir: String) -> [String] {
        [rev(dir), rev(dir, "origin/main"), git(["status", "--porcelain", "--ignore-submodules=none"], in: dir)]
    }

    /// Copies of `template` for one case: the clone named to the script, and the other one.
    private func pair(_ name: String, from template: String) throws -> (named: String, other: String) {
        let dir = base + "/" + name
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: template, toPath: dir + "/it's named")
        try FileManager.default.copyItem(atPath: clone, toPath: dir + "/other")
        return (dir + "/it's named", dir + "/other")
    }

    // spec-example: local-copy-source / update takes the clone to the commit agreed on
    func testUpdateTakesTheCloneToTheCommitAgreedOn() throws {
        // a clone one commit behind, with a submodule that the commit moves and that is changed here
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
        git(["fetch", "-q", "--no-recurse-submodules"], in: withSub)
        try "local change".write(toFile: withSub + "/sub/f", atomically: true, encoding: .utf8)

        for name in ["plain", "upstream", "origin-gone", "hook", "submodule"] {
            let template = name == "submodule" ? withSub : clone
            let (named, other) = try pair(name, from: template)
            let x = rev(named), y = rev(named, "origin/main"), otherBefore = snapshot(other), ran = base + "/" + name + "/hook-ran"
            if name == "origin-gone" { git(["remote", "set-url", "origin", base + "/no-such-repository"], in: named) }
            if name == "hook" {
                try "#!/bin/sh\necho ran > '\(ran)'\n".write(toFile: named + "/.git/hooks/post-merge", atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: named + "/.git/hooks/post-merge")
            }
            let checked = try script(["check", named, x, y], other: other)
            XCTAssertEqual(checked.status, 0, "\(name): \(checked.output)")
            if name == "upstream" {
                git(["remote", "add", "fork", super_], in: named)
                git(["fetch", "-q", "--no-recurse-submodules", "fork"], in: named)
                git(["branch", "-q", "--set-upstream-to=fork/main"], in: named)
            }
            let updated = try script(["update", named, x, y, checked.output], other: other)
            XCTAssertEqual(updated.status, 0, "\(name): \(updated.output)")
            XCTAssertEqual(rev(named), y, name)
            XCTAssertEqual(rev(named, "origin/main"), y, name)
            XCTAssertEqual(git(["status", "--porcelain", "--ignore-submodules=all"], in: named), "", name)
            XCTAssertEqual(snapshot(other), otherBefore, name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: ran), "the hook ran")
            if name == "submodule" { XCTAssertEqual(try String(contentsOfFile: named + "/sub/f", encoding: .utf8), "local change") }
        }
    }

    // spec-example: local-copy-source / update refuses and changes nothing
    func testUpdateRefusesAndChangesNothing() throws {
        let fm = FileManager.default, nowhere = String(repeating: "1", count: 40)
        struct Case {
            let label: String, by: String
            var folder: (String) -> String = { $0 }
            var commits: ((String) -> (String, String))?
            var prepare: (String, String) throws -> Void = { _, _ in }   // before `check`: the clone, the other clone
            var change: (String, String) throws -> Void = { _, _ in }    // between `check` and `update`
        }
        let commondir = { (named: String, other: String) in
            try (other + "/.git\n").write(toFile: named + "/.git/commondir", atomically: true, encoding: .utf8)
        }
        let cases = [
            Case(label: "subdirectory", by: "check", folder: { $0 + "/sub" },
                 prepare: { named, _ in try fm.createDirectory(atPath: named + "/sub", withIntermediateDirectories: true) }),
            Case(label: "symbolic link", by: "check", folder: { $0 + "-link" },
                 prepare: { named, _ in try fm.createSymbolicLink(atPath: named + "-link", withDestinationPath: named) }),
            Case(label: "trailing slash", by: "check", folder: { $0 + "/" }),
            Case(label: "no .git", by: "check", folder: { $0 + "-empty" },
                 prepare: { named, _ in try fm.createDirectory(atPath: named + "-empty", withIntermediateDirectories: true) }),
            Case(label: "commondir", by: "check", prepare: commondir),
            Case(label: "link in .git", by: "check",
                 prepare: { named, other in try fm.createSymbolicLink(atPath: named + "/.git/extra", withDestinationPath: other) }),
            Case(label: "another commit", by: "check", commits: { [to] _ in (to, to) }),
            Case(label: "commit not held", by: "check", commits: { [from] _ in (from, nowhere) }),
            Case(label: "commit of its own", by: "check", commits: { [to] named in (self.rev(named), to) },
                 prepare: { named, _ in self.commit(named, "local.txt") }),
            Case(label: "detached", by: "check", prepare: { named, _ in self.git(["checkout", "-q", "--detach"], in: named) }),
            Case(label: "replaced", by: "update", change: { [clone] named, _ in
                try fm.removeItem(atPath: named); try fm.copyItem(atPath: clone, toPath: named) }),
            Case(label: "branch switched", by: "update", change: { named, _ in self.git(["checkout", "-q", "-b", "other"], in: named) }),
            Case(label: "commit made", by: "update", change: { named, _ in self.commit(named, "local.txt") }),
            Case(label: "commondir added", by: "update", change: commondir),
            Case(label: "moved behind a link", by: "update", change: { named, _ in
                try fm.moveItem(atPath: named, toPath: named + "-moved")
                try fm.createSymbolicLink(atPath: named, withDestinationPath: named + "-moved") }),
            Case(label: "file in the way", by: "update", prepare: { named, _ in
                try "mine".write(toFile: named + "/b.txt", atomically: true, encoding: .utf8) }),
        ]
        for (i, c) in cases.enumerated() {
            let (named, other) = try pair("refused-\(i)", from: clone)
            try c.prepare(named, other)
            let (x, y) = c.commits?(named) ?? (from, to)
            let otherBefore = snapshot(other)
            var before = snapshot(named)
            let checked = try script(["check", c.folder(named), x, y], other: other)
            XCTAssertEqual(checked.status, c.by == "check" ? 3 : 0, "\(c.label): \(checked.output)")
            if c.by == "check" {
                XCTAssertTrue(checked.output.hasPrefix("refused, nothing changed: "), "\(c.label): \(checked.output)")
            } else {
                try c.change(named, other)
                before = snapshot(named)
            }
            // a token never opens what `check` refused
            let token = c.by == "check" ? nowhere : checked.output
            let updated = try script(["update", c.folder(named), x, y, token], other: other)
            XCTAssertEqual(updated.status, 3, "\(c.label): \(updated.output)")
            XCTAssertTrue(updated.output.contains("refused, nothing changed: "), "\(c.label): \(updated.output)")
            XCTAssertEqual(snapshot(named), before, c.label)
            XCTAssertEqual(snapshot(other), otherBefore, c.label)
        }
    }

    // spec-example: local-copy-source / update that git stops partway
    func testUpdateThatGitStopsPartway() throws {
        let (named, other) = try pair("partway", from: clone)
        let checked = try script(["check", named, from, to], other: other)
        XCTAssertEqual(checked.status, 0, checked.output)
        // another git process holds the branch: git writes the files, then cannot move the branch
        XCTAssertTrue(FileManager.default.createFile(atPath: named + "/.git/refs/heads/main.lock", contents: nil))
        let updated = try script(["update", named, from, to, checked.output], other: other)
        XCTAssertEqual(updated.status, 4, updated.output)
        XCTAssertTrue(updated.output.contains("may not match its version"), updated.output)
    }

    func testWrongArguments() throws {
        let (named, other) = try pair("arguments", from: clone)
        for arguments in [[], ["check", named], ["check", named, "HEAD", to], ["check", named, from, "origin/main"],
                          ["update", named, from, to], ["pull", named, from, to]] {
            XCTAssertEqual(try script(arguments, other: other).status, 64, arguments.joined(separator: " "))
        }
    }
}

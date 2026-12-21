import XCTest

/// The look-up skill's `update-clone.sh`, run on real clones. Each case works on copies of one
/// clone at commit `from`, whose last fetch brought commit `to` (which changes `a.txt` and adds
/// `b.txt`), while the environment names another clone (`other`), which must stay as it is.
final class UpdateCloneTests: GitTestCase {
    private var clone = "", from = "", to = "", home = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        let origin = base + "/origin.git", work = base + "/work"
        clone = base + "/clone"; home = base + "/user"
        git(["init", "-q", "--bare", origin])
        git(["clone", "-q", origin, work])
        try put("ignored.txt\n", work + "/.gitignore")
        try put("*.txt filter=probe\n", work + "/.gitattributes")   // `probe` is defined only where a case says so
        try put("kept\n", work + "/kept.txt")
        try put("first\n", work + "/a.txt")
        git(["add", "."], in: work); git(["commit", "-q", "-m", "x"], in: work)
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, clone])
        try put("second\n", work + "/a.txt")
        try put("second\n", work + "/b.txt")
        try put("second\n", work + "/ignored.txt")
        git(["add", "-f", "."], in: work); git(["commit", "-q", "-m", "y"], in: work)
        git(["push", "-q", "origin", "main"], in: work)
        git(["fetch", "-q"], in: clone)
        from = rev(clone); to = rev(work)
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
        // the user's own configuration, which applies in every case
        try put("[submodule]\n\trecurse = true\n[merge]\n\tautoStash = true\n", home + "/.gitconfig")
    }

    private func put(_ text: String, _ path: String) throws {
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// Run the script with the environment pointing git at `other`.
    private func script(_ arguments: [String], other: String) throws -> (status: Int32, output: String) {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [packageRoot.appendingPathComponent("plugins/livedocs/skills/look-up/scripts/update-clone.sh").path] + arguments
        p.environment = ["PATH": ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin", "HOME": home,
                         "GIT_DIR": other + "/.git", "GIT_WORK_TREE": other, "GIT_INDEX_FILE": other + "/.git/index"]
        p.standardOutput = out; p.standardError = FileHandle.nullDevice
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, text.trimmingCharacters(in: .newlines))
    }

    /// Every file outside `.git`, with its content.
    private func files(_ dir: String) -> [String: Data] {
        var out: [String: Data] = [:]
        for case let name as String in FileManager.default.enumerator(atPath: dir) ?? .init() where !name.hasPrefix(".git/") {
            out[name] = FileManager.default.contents(atPath: dir + "/" + name) ?? Data()
        }
        return out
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
        try put("second", subOrigin + "/f")
        git(["commit", "-q", "-am", "b"], in: subOrigin)
        git(file + ["pull", "-q", "origin", "main"], in: superWork + "/sub")
        git(["commit", "-q", "-am", "b"], in: superWork)
        git(["push", "-q", "origin", "main"], in: superWork)
        git(["fetch", "-q", "--no-recurse-submodules"], in: withSub)
        try put("local change", withSub + "/sub/f")
        let ranInSub = base + "/submodule-program-ran"
        try put("* filter=probe\n", withSub + "/.git/modules/sub/info/attributes")
        for (key, value) in [("filter.probe.clean", "touch '\(ranInSub)'; cat"), ("core.fsmonitor", "touch '\(ranInSub)'; false")] {
            git(["config", "-f", withSub + "/.git/modules/sub/config", key, value])
        }

        for name in ["plain", "upstream", "origin-gone", "hook", "submodule", "local-change"] {
            let (named, other) = try pair(name, from: name == "submodule" ? withSub : clone)
            let x = rev(named), y = rev(named, "origin/main"), ran = base + "/" + name + "/hook-ran"
            let otherBefore = files(other), otherHead = rev(other)
            if name == "origin-gone" { git(["remote", "set-url", "origin", base + "/no-such-repository"], in: named) }
            if name == "local-change" { try put("mine\n", named + "/kept.txt") }
            if name == "hook" {
                try put("#!/bin/sh\necho ran > '\(ran)'\n", named + "/.git/hooks/post-merge")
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
            XCTAssertFalse(FileManager.default.fileExists(atPath: ranInSub), "a program of the submodule's configuration ran")
            XCTAssertEqual(rev(named), y, name)
            XCTAssertEqual(rev(named, "origin/main"), y, name)
            XCTAssertEqual(git(["stash", "list"], in: named), "", name)
            XCTAssertEqual(git(["diff", "HEAD", "--name-only", "--ignore-submodules=all"], in: named),
                           name == "local-change" ? "kept.txt\n" : "", name)
            if name == "local-change" { XCTAssertEqual(files(named)["kept.txt"], Data("mine\n".utf8)) }
            if name == "submodule" { XCTAssertEqual(files(named)["sub/f"], Data("local change".utf8)) } else {
                XCTAssertEqual(files(named)["a.txt"], Data("second\n".utf8), name)
                XCTAssertEqual(files(named)["b.txt"], Data("second\n".utf8), name)
            }
            XCTAssertEqual(files(other), otherBefore, name)
            XCTAssertEqual(rev(other), otherHead, name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: ran), "the hook ran")
        }
    }

    // spec-example: local-copy-source / update refuses and leaves the clone as it was
    func testUpdateRefusesAndLeavesTheCloneAsItWas() throws {
        let fm = FileManager.default, nowhere = String(repeating: "1", count: 40), ran = base + "/program-ran"
        struct Case {
            let label: String, by: String, why: String
            var folder: (String) -> String = { $0 }
            var commits: ((String) -> (String, String))?
            var prepare: (String, String) throws -> Void = { _, _ in }   // before `check`: the clone, the other clone
            var change: (String, String) throws -> Void = { _, _ in }    // between `check` and `update`
        }
        let path = "is not the real path", own = "no .git directory", data = "leads to other data"
        let config = "its .git/config sets ", work = "work tree of its own", checkout = "is not the one that was checked"
        let git1 = "git did not fast-forward it"
        let filter = { (named: String, _: String) in
            for step in ["clean", "smudge"] { self.git(["config", "filter.probe.\(step)", "touch '\(ran)'; cat"], in: named) }
        }
        let cases = [
            Case(label: "subdirectory", by: "check", why: own, folder: { $0 + "/sub" },
                 prepare: { named, _ in try fm.createDirectory(atPath: named + "/sub", withIntermediateDirectories: true) }),
            Case(label: "symbolic link", by: "check", why: path, folder: { $0 + "-link" },
                 prepare: { named, _ in try fm.createSymbolicLink(atPath: named + "-link", withDestinationPath: named) }),
            Case(label: "trailing slash", by: "check", why: path, folder: { $0 + "/" }),
            Case(label: "no .git", by: "check", why: own, folder: { $0 + "-empty" },
                 prepare: { named, _ in try fm.createDirectory(atPath: named + "-empty", withIntermediateDirectories: true) }),
            Case(label: ".git file", by: "check", why: own, prepare: { named, _ in
                try fm.moveItem(atPath: named + "/.git", toPath: named + "-data")
                try self.put("gitdir: \(named)-data\n", named + "/.git") }),
            Case(label: "empty .git", by: "check", why: work, folder: { $0 + "/inner" },
                 prepare: { named, _ in try fm.createDirectory(atPath: named + "/inner/.git", withIntermediateDirectories: true) }),
            Case(label: "commondir", by: "check", why: data,
                 prepare: { named, other in try self.put(other + "/.git\n", named + "/.git/commondir") }),
            Case(label: "link in .git", by: "check", why: data,
                 prepare: { named, other in try fm.createSymbolicLink(atPath: named + "/.git/extra", withDestinationPath: other) }),
            Case(label: "alternates", by: "check", why: data,
                 prepare: { named, other in try self.put(other + "/.git/objects\n", named + "/.git/objects/info/alternates") }),
            Case(label: "filter", by: "check", why: config + "filter.probe.clean", prepare: filter),
            Case(label: "configured hook", by: "check", why: config + "hook.probe.event", prepare: { named, _ in
                self.git(["config", "hook.probe.event", "post-merge"], in: named)
                self.git(["config", "hook.probe.command", "touch '\(ran)'"], in: named) }),
            Case(label: "include", by: "check", why: config + "include.path",
                 prepare: { named, _ in self.git(["config", "include.path", "/nonexistent"], in: named) }),
            Case(label: "work tree", by: "check", why: config + "core.worktree",
                 prepare: { named, other in self.git(["config", "core.worktree", named], in: named) }),
            Case(label: "another commit", by: "check", why: "it is not at commit", commits: { [to] _ in (to, to) }),
            Case(label: "commit not held", by: "check", why: "it does not hold commit", commits: { [from] _ in (from, nowhere) }),
            Case(label: "commit of its own", by: "check", why: "commits of its own", commits: { [to] named in (self.rev(named), to) },
                 prepare: { named, _ in self.commit(named, "local") }),
            Case(label: "detached", by: "check", why: "no branch is checked out",
                 prepare: { named, _ in self.git(["checkout", "-q", "--detach"], in: named) }),
            Case(label: "replaced", by: "update", why: checkout, change: { [clone] named, _ in
                try fm.moveItem(atPath: named, toPath: named + "-moved"); try fm.copyItem(atPath: clone, toPath: named) }),
            Case(label: "branch switched", by: "update", why: checkout,
                 change: { named, _ in self.git(["checkout", "-q", "-b", "other"], in: named) }),
            Case(label: "commit made", by: "update", why: "it is not at commit", change: { named, _ in self.commit(named, "local") }),
            Case(label: "filter added", by: "update", why: config + "filter.probe.clean", change: filter),
            Case(label: "moved behind a link", by: "update", why: path, change: { named, _ in
                try fm.moveItem(atPath: named, toPath: named + "-moved")
                try fm.createSymbolicLink(atPath: named, withDestinationPath: named + "-moved") }),
            Case(label: "local change in the way", by: "update", why: git1,
                 prepare: { named, _ in try self.put("mine\n", named + "/a.txt") }),
            Case(label: "untracked file in the way", by: "update", why: git1,
                 prepare: { named, _ in try self.put("mine\n", named + "/b.txt") }),
            Case(label: "ignored file in the way", by: "update", why: git1,
                 prepare: { named, _ in try self.put("mine\n", named + "/ignored.txt") }),
            Case(label: "index held", by: "update", why: git1,
                 change: { named, _ in XCTAssertTrue(fm.createFile(atPath: named + "/.git/index.lock", contents: nil)) }),
        ]
        for (i, c) in cases.enumerated() {
            let (named, other) = try pair("refused-\(i)", from: clone)
            try c.prepare(named, other)
            let (x, y) = c.commits?(named) ?? (from, to)
            let state = { (dir: String) in [self.rev(dir), self.rev(dir, "origin/main")] }
            let otherBefore = (files(other), state(other))
            var before = (files(named), state(named))
            try? fm.removeItem(atPath: ran)   // git ran it for the test itself, not for the script
            let checked = try script(["check", c.folder(named), x, y], other: other)
            XCTAssertEqual(checked.status, c.by == "check" ? 3 : 0, "\(c.label): \(checked.output)")
            if c.by == "check" {
                XCTAssertTrue(checked.output.hasPrefix("refused") && checked.output.contains(c.why), "\(c.label): \(checked.output)")
            } else {
                try c.change(named, other)
                before = (files(named), state(named))
                try? fm.removeItem(atPath: ran)
            }
            // a token never opens what `check` refused
            let token = c.by == "check" ? nowhere : checked.output
            let updated = try script(["update", c.folder(named), x, y, token], other: other)
            XCTAssertEqual(updated.status, 3, "\(c.label): \(updated.output)")
            XCTAssertTrue(updated.output.contains("refused") && updated.output.contains(c.why), "\(c.label): \(updated.output)")
            XCTAssertFalse(fm.fileExists(atPath: ran), "\(c.label): the program ran")
            XCTAssertEqual(files(named), before.0, c.label)
            XCTAssertEqual(state(named), before.1, c.label)
            XCTAssertEqual(files(other), otherBefore.0, c.label)
            XCTAssertEqual(state(other), otherBefore.1, c.label)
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

    /// The settings the script accepts are the ones the spec lists, no more and no fewer.
    func testAcceptedSettings() throws {
        let accepted = ["core.logallrefupdates", "remote.fork.url", "remote.fork.fetch", "remote.fork.gh-resolved", "branch.a.b.remote",
                        "branch.a.b.merge", "branch.a.b.vscode-merge-base", "submodule.active", "submodule.a.url", "submodule.a.active", "user.name", "user.email"]
        let refused = ["core.fsmonitor", "core.hooksPath", "remote.fork.promisor", "remote.fork.url.x", "branch.main.mergeOptions",
                       "submodule.recurse", "submodule.a.update", "extensions.worktreeConfig", "merge.autoStash", "user.x.name", "core.x.bare"]
        for (i, key) in (accepted + refused).enumerated() {
            let (named, other) = try pair("setting-\(i)", from: clone)
            git(["config", key, "true"], in: named)
            let checked = try script(["check", named, from, to], other: other)
            XCTAssertEqual(checked.status, i < accepted.count ? 0 : 3, "\(key): \(checked.output)")
        }
    }
}

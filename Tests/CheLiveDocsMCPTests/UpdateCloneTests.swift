import XCTest

/// The look-up skill's `update-clone.sh`, run on real clones. Each case works on copies of one
/// clone at commit `from`, whose last fetch brought commit `to` (which changes `a.txt` and adds
/// `b.txt`, `ignored.txt` and `new/c.txt`), while the environment names another clone (`other`), which must stay as it is.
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
        try FileManager.default.createDirectory(atPath: work + "/folder", withIntermediateDirectories: true)
        try put("first\n", work + "/folder/d.txt")
        git(["add", "."], in: work); git(["commit", "-q", "-m", "x"], in: work)
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(["clone", "-q", origin, clone])
        try put("second\n", work + "/a.txt")
        try put("second\n", work + "/b.txt")
        try put("second\n", work + "/ignored.txt")
        try put("second\n", work + "/folder/d.txt")
        try FileManager.default.createDirectory(atPath: work + "/new", withIntermediateDirectories: true)
        try put("second\n", work + "/new/c.txt")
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

    /// A clone with the submodule `sub`, one commit behind an upstream that `change` made. The
    /// submodule's own configuration names programs that write `submodule-program-ran`.
    private func cloneWithSubmodule(_ name: String, ignored: Bool = false, change: (_ work: String) throws -> Void) throws -> String {
        let file = ["-c", "protocol.file.allow=always"], subOrigin = base + "/\(name)-sub"
        let origin = base + "/\(name).git", work = base + "/\(name)-work", clone = base + "/" + name
        git(["init", "-q", subOrigin]); commit(subOrigin, "f")
        git(["init", "-q", "--bare", origin]); git(["clone", "-q", origin, work])
        git(file + ["submodule", "--quiet", "add", subOrigin, "sub"], in: work)
        if ignored { git(["config", "-f", ".gitmodules", "submodule.sub.ignore", "all"], in: work); git(["add", ".gitmodules"], in: work) }
        git(["commit", "-q", "-m", "x"], in: work)
        git(["push", "-q", "-u", "origin", "main"], in: work)
        git(file + ["clone", "-q", "--recurse-submodules", origin, clone])
        try change(work)
        git(["add", "-A", "."], in: work); git(["commit", "-q", "-m", "y"], in: work)
        git(["push", "-q", "--no-recurse-submodules", "origin", "main"], in: work)
        git(["fetch", "-q", "--no-recurse-submodules"], in: clone)
        try put("local change", clone + "/sub/f")
        let ran = base + "/submodule-program-ran"
        try put("* filter=probe\n", clone + "/.git/modules/sub/info/attributes")
        for (key, value) in [("filter.probe.clean", "touch '\(ran)'; cat"), ("core.fsmonitor", "touch '\(ran)'; false")] {
            git(["config", "-f", clone + "/.git/modules/sub/config", key, value])
        }
        return clone
    }

    // spec-example: local-copy-source / update takes the clone to the commit agreed on
    func testUpdateTakesTheCloneToTheCommitAgreedOn() throws {
        let fm = FileManager.default
        let withSub = try cloneWithSubmodule("with-sub") { try self.put("second\n", $0 + "/a.txt") }
        let hook = { (path: String, ran: String) in
            try self.put("#!/bin/sh\necho ran > '\(ran)'\n", path)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        for name in ["plain", "upstream", "origin-gone", "hook file", "hooksPath", "submodule", "untracked"] {
            let (named, other) = try pair(name, from: name == "submodule" ? withSub : clone)
            let x = rev(named), y = rev(named, "origin/main"), ran = base + "/" + name + "/hook-ran"
            let otherBefore = files(other), otherHead = rev(other), config = try String(contentsOfFile: home + "/.gitconfig", encoding: .utf8)
            defer { try? put(config, home + "/.gitconfig") }
            if name == "origin-gone" { git(["remote", "set-url", "origin", base + "/no-such-repository"], in: named) }
            if name == "hook file" { try hook(named + "/.git/hooks/post-merge", ran) }
            if name == "hooksPath" {
                try fm.createDirectory(atPath: home + "/hooks", withIntermediateDirectories: true)
                try hook(home + "/hooks/post-merge", ran)
                try put(config + "[core]\n\thooksPath = \(home)/hooks\n", home + "/.gitconfig")
            }
            if name == "untracked" { try put("mine\n", named + "/note"); try put("mine\n", named + "/.DS_Store") }
            let checked = try script(["check", named, x, y], other: other)
            XCTAssertEqual(checked.status, 0, "\(name): \(checked.output)")
            if name == "upstream" {
                git(["remote", "add", "fork", base + "/with-sub.git"], in: named)
                git(["fetch", "-q", "--no-recurse-submodules", "fork"], in: named)
                git(["branch", "-q", "--set-upstream-to=fork/main"], in: named)
            }
            let updated = try script(["update", named, x, y, checked.output], other: other)
            XCTAssertEqual(updated.status, 0, "\(name): \(updated.output)")
            XCTAssertFalse(fm.fileExists(atPath: base + "/submodule-program-ran"), "a program of the submodule's configuration ran")
            XCTAssertEqual(rev(named), y, name)
            XCTAssertEqual(rev(named, "origin/main"), y, name)
            XCTAssertEqual(git(["diff", "HEAD", "--name-only", "--ignore-submodules=all"], in: named), "", name)
            let now = files(named)
            if name == "submodule" { XCTAssertEqual(now["sub/f"], Data("local change".utf8)) } else {
                for path in ["a.txt", "b.txt", "ignored.txt", "folder/d.txt", "new/c.txt"] {
                    XCTAssertEqual(now[path], Data("second\n".utf8), "\(name): \(path)")
                }
            }
            if name == "untracked" { XCTAssertEqual([now["note"], now[".DS_Store"]], [Data("mine\n".utf8), Data("mine\n".utf8)]) }
            XCTAssertEqual(files(other), otherBefore, name)
            XCTAssertEqual(rev(other), otherHead, name)
            XCTAssertFalse(fm.fileExists(atPath: ran), "\(name): the hook ran")
        }
    }

    // spec-example: local-copy-source / update refuses before it changes anything
    func testUpdateRefusesBeforeItChangesAnything() throws {
        let fm = FileManager.default, nowhere = String(repeating: "1", count: 40), ran = base + "/program-ran"
        struct Case {
            let label: String, by: String, why: String
            var template: String?   // instead of `clone`
            var folder: (String) -> String = { $0 }
            var commits: ((String) -> (String, String))?
            var prepare: (String, String) throws -> Void = { _, _ in }   // before `check`: the clone, the other clone
            var change: (String, String) throws -> Void = { _, _ in }    // between `check` and `update`
        }
        let path = "is not the real path", own = "no .git directory", data = "leads to other data"
        let config = "its .git/config sets ", work = "work tree of its own", checkout = "is not the one that was checked"
        let modules = "changes a submodule", changed = "it holds changes that are not committed", marked = "told to overlook changes"
        let stands = "adds a file where "
        let moved = try cloneWithSubmodule("moved-sub") { self.git(["commit", "-q", "--allow-empty", "-m", "2"], in: $0 + "/sub") }
        let hidden = try cloneWithSubmodule("hidden-sub", ignored: true) {
            self.git(["commit", "-q", "--allow-empty", "-m", "2"], in: $0 + "/sub")
            self.git(["update-index", "--cacheinfo", "160000,\(self.rev($0 + "/sub")),sub"], in: $0) }
        let replaced = try cloneWithSubmodule("replaced-sub") {
            self.git(["rm", "-q", "-f", "sub"], in: $0); try self.put("a file\n", $0 + "/sub") }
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
            Case(label: "grafts", by: "check", why: "changes the history", commits: { [to] named in (self.rev(named), to) }, prepare: { [to] named, _ in
                self.commit(named, "local")
                try self.put("\(to) \(self.rev(named))\n", named + "/.git/info/grafts") }),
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
            Case(label: "commit of its own", by: "check", why: "does not follow from commit", commits: { [to] named in (self.rev(named), to) },
                 prepare: { named, _ in self.commit(named, "local") }),
            Case(label: "detached", by: "check", why: "no branch is checked out",
                 prepare: { named, _ in self.git(["checkout", "-q", "--detach"], in: named) }),
            Case(label: "submodule moved", by: "check", why: modules, template: moved),
            Case(label: "submodule moved, ignored", by: "check", why: modules, template: hidden),
            Case(label: "submodule replaced", by: "check", why: modules, template: replaced),
            Case(label: "local change", by: "check", why: changed,
                 prepare: { named, _ in try self.put("mine\n", named + "/kept.txt") }),
            Case(label: "staged change", by: "check", why: changed, prepare: { named, _ in
                try self.put("mine\n", named + "/a.txt"); self.git(["add", "a.txt"], in: named) }),
            Case(label: "deleted file", by: "check", why: changed,
                 prepare: { named, _ in try fm.moveItem(atPath: named + "/a.txt", toPath: named + "-a.txt") }),
            Case(label: "folder replaced by a link", by: "check", why: changed, prepare: { named, _ in
                try fm.moveItem(atPath: named + "/folder", toPath: named + "-folder")
                try fm.createSymbolicLink(atPath: named + "/folder", withDestinationPath: named + "-folder") }),
            Case(label: "assume-unchanged", by: "check", why: marked, prepare: { named, _ in
                self.git(["update-index", "--assume-unchanged", "a.txt"], in: named); try self.put("mine\n", named + "/a.txt") }),
            Case(label: "skip-worktree", by: "check", why: marked, prepare: { named, _ in
                self.git(["update-index", "--skip-worktree", "a.txt"], in: named); try self.put("mine\n", named + "/a.txt") }),
            Case(label: "untracked file in the way", by: "check", why: stands + "b.txt",
                 prepare: { named, _ in try self.put("mine\n", named + "/b.txt") }),
            Case(label: "ignored file in the way", by: "check", why: stands + "ignored.txt",
                 prepare: { named, _ in try self.put("mine\n", named + "/ignored.txt") }),
            Case(label: "link in the way", by: "check", why: stands + "new", prepare: { named, _ in
                try fm.createDirectory(atPath: named + "-new", withIntermediateDirectories: true)
                try fm.createSymbolicLink(atPath: named + "/new", withDestinationPath: named + "-new") }),
            Case(label: "replaced", by: "update", why: checkout, change: { [clone] named, _ in
                try fm.moveItem(atPath: named, toPath: named + "-moved"); try fm.copyItem(atPath: clone, toPath: named) }),
            Case(label: "branch switched", by: "update", why: checkout,
                 change: { named, _ in self.git(["checkout", "-q", "-b", "other"], in: named) }),
            Case(label: "commit made", by: "update", why: "it is not at commit", change: { named, _ in self.commit(named, "local") }),
            Case(label: "filter added", by: "update", why: config + "filter.probe.clean", change: filter),
            Case(label: "moved behind a link", by: "update", why: path, change: { named, _ in
                try fm.moveItem(atPath: named, toPath: named + "-moved")
                try fm.createSymbolicLink(atPath: named, withDestinationPath: named + "-moved") }),
            Case(label: "changed after the check", by: "update", why: changed,
                 change: { named, _ in try self.put("mine\n", named + "/kept.txt") }),
        ]
        for (i, c) in cases.enumerated() {
            let (named, other) = try pair("refused-\(i)", from: c.template ?? clone)
            try c.prepare(named, other)
            let (x, y) = c.commits?(named) ?? (c.template == nil ? (from, to) : (rev(named), rev(named, "origin/main")))
            let state = { (dir: String) in [self.rev(dir), self.rev(dir, "origin/main")] }
            let otherBefore = (files(other), state(other))
            var before = (files(named), state(named))
            try? fm.removeItem(atPath: ran)   // git ran it for the test itself, not for the script
            let checked = try script(["check", c.folder(named), x, y], other: other)
            XCTAssertEqual(checked.status, c.by == "check" ? 3 : 0, "\(c.label): \(checked.output)")
            if c.by == "check" {
                XCTAssertTrue(checked.output.hasPrefix("refused, nothing was changed: ") && checked.output.contains(c.why), "\(c.label): \(checked.output)")
            } else {
                try c.change(named, other)
                before = (files(named), state(named))
                try? fm.removeItem(atPath: ran)
            }
            // a token never opens what `check` refused
            let token = c.by == "check" ? nowhere : checked.output
            let updated = try script(["update", c.folder(named), x, y, token], other: other)
            XCTAssertEqual(updated.status, 3, "\(c.label): \(updated.output)")
            XCTAssertTrue(updated.output.hasPrefix("refused, nothing was changed: ") && updated.output.contains(c.why), "\(c.label): \(updated.output)")
            XCTAssertFalse(fm.fileExists(atPath: ran), "\(c.label): the program ran")
            XCTAssertEqual(files(named), before.0, c.label)
            XCTAssertEqual(state(named), before.1, c.label)
            XCTAssertEqual(files(other), otherBefore.0, c.label)
            XCTAssertEqual(state(other), otherBefore.1, c.label)
        }
    }

    // spec-example: local-copy-source / update that git does not finish
    func testUpdateThatGitDoesNotFinish() throws {
        for (name, lock, wrote) in [("branch", "refs/heads/main.lock", true), ("index", "index.lock", false)] {
            let (named, other) = try pair("held-" + name, from: clone)
            let checked = try script(["check", named, from, to], other: other)
            XCTAssertEqual(checked.status, 0, checked.output)
            XCTAssertTrue(FileManager.default.createFile(atPath: named + "/.git/" + lock, contents: nil))
            let updated = try script(["update", named, from, to, checked.output], other: other)
            XCTAssertEqual(updated.status, 4, "\(name): \(updated.output)")
            XCTAssertTrue(updated.output.contains("may not match its version"), updated.output)
            XCTAssertEqual(rev(named), from, name)
            XCTAssertEqual(files(named)["a.txt"], Data((wrote ? "second\n" : "first\n").utf8), name)
        }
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
                        "branch.a.b.merge", "branch.a.b.vscode-merge-base", "submodule.active", "submodule.a.url", "submodule.a.active", "user.name", "user.email", "lfs.repositoryformatversion"]
        let refused = ["core.fsmonitor", "core.hooksPath", "remote.fork.promisor", "remote.fork.url.x", "branch.main.mergeOptions",
                       "submodule.recurse", "submodule.a.update", "extensions.worktreeConfig", "merge.autoStash", "user.x.name", "core.x.bare", "lfs.customtransfer.x.path"]
        for (i, key) in (accepted + refused).enumerated() {
            let (named, other) = try pair("setting-\(i)", from: clone)
            git(["config", key, "true"], in: named)
            let checked = try script(["check", named, from, to], other: other)
            XCTAssertEqual(checked.status, i < accepted.count ? 0 : 3, "\(key): \(checked.output)")
        }
    }
}

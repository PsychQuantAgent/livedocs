import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A GitHub repository named as `owner/name`. Each part is letters, digits, `.`, `_`
/// and `-`, and neither part is `.` or `..`. Identity is compared case-insensitively,
/// as GitHub does, never as a substring of a URL.
public struct RepoID: Sendable, Equatable, CustomStringConvertible {
    public let owner: String
    public let name: String

    public init?(owner: String, name: String) {
        guard RepoID.isValidPart(owner), RepoID.isValidPart(name) else { return nil }
        self.owner = owner
        self.name = name
    }

    /// Parse `owner/name`. Anything else — one part, three parts, a space, `..` —
    /// is nil.
    public init?(parsing text: String) {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return nil }
        self.init(owner: parts[0], name: parts[1])
    }

    /// The repository a GitHub remote URL names: `https://` or `ssh://` (optional user
    /// information and port) or `git@github.com:`, host `github.com`, with or without
    /// `.git`. Any other scheme or host is nil.
    public static func fromGitHubURL(_ url: String) -> RepoID? {
        // compared as written: spaces kept inside quotes in a git config are part of the value
        let s = url
        var rest: Substring
        // `git@` written exactly so; only the host compares case-insensitively (by bytes: the
        // prefix is ASCII, so dropping its byte count leaves the rest as written)
        let scp: [UInt8] = Array("git@".utf8), host: [UInt8] = Array("github.com:".utf8), b: [UInt8] = Array(s.utf8)
        func lowercased(_ byte: UInt8) -> UInt8 { byte >= 0x41 && byte <= 0x5A ? byte + 0x20 : byte }
        let start = scp.count + host.count
        if b.starts(with: scp), b.count >= start, b[scp.count..<start].map(lowercased) == host {
            rest = Substring(String(decoding: b[start...], as: UTF8.self))
        } else if let scheme = s.range(of: "://") {
            guard ["https", "ssh"].contains(s[..<scheme.lowerBound].lowercased()) else { return nil }
            var after = s[scheme.upperBound...]
            // drop userinfo (`git@`, `user:token@`) before the host
            if let slash = after.firstIndex(of: "/"), let at = after[..<slash].lastIndex(of: "@") {
                // user information: RFC 3986 characters only
                let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~!$&'()*+,;=:%")
                guard after[..<at].allSatisfy({ allowed.contains($0) }) else { return nil }
                after = after[after.index(after: at)...]
            }
            guard let slash = after.firstIndex(of: "/") else { return nil }
            var host = after[..<slash].lowercased()
            if let colon = host.firstIndex(of: ":") {
                let port = host[host.index(after: colon)...]
                guard !port.isEmpty, port.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
                host = String(host[..<colon])
            }
            guard host == "github.com" else { return nil }
            rest = after[after.index(after: slash)...]
        } else {
            return nil
        }
        if rest.lowercased().hasSuffix(".git") { rest = rest.dropLast(4) }
        return RepoID(parsing: String(rest))
    }

    public var description: String { "\(owner)/\(name)" }

    /// Same repository, compared as GitHub compares it.
    public func sameRepo(as other: RepoID) -> Bool {
        owner.lowercased() == other.owner.lowercased() && name.lowercased() == other.name.lowercased()
    }

    static func isValidPart(_ s: String) -> Bool {
        guard !s.isEmpty, s != ".", s != ".." else { return false }
        return s.unicodeScalars.allSatisfy { c in
            (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9")
                || c == "." || c == "_" || c == "-"
        }
    }
}

/// A copy of a repository's files already on this machine: an installed Claude Code
/// plugin or a git clone under a root the user listed.
public struct LocalCopy: Sendable, Equatable {
    public enum Kind: String, Sendable { case plugin, clone }

    public let kind: Kind
    /// Which copy: `<plugin>@<marketplace>` or the clone directory.
    public let copy: String
    /// The real path every read of this copy stays inside.
    public let root: String
    /// The installed version, or the commit `HEAD` names.
    public let version: String?
    /// The remote's version as of the last sync, when known: the version the marketplace
    /// lists, or the commit a clone's upstream names (which the clone already holds).
    public let remoteVersion: String?
    /// true / false when known; nil when it cannot be determined (never "not newer").
    public let remoteNewer: Bool?
    /// What "the last sync" was: `last marketplace update` or `last fetch`.
    public let asOf: String
    /// The address `fetch_docs` takes for the copy's root.
    public let address: String
    /// The folder of the repository that the copy's root is: "" for the whole repository,
    /// nil when the records do not say.
    public let repositoryFolder: String?

    public init(kind: Kind, copy: String, root: String, version: String?, remoteVersion: String?,
                remoteNewer: Bool?, asOf: String, address: String, repositoryFolder: String?) {
        self.kind = kind
        self.copy = copy
        self.root = root
        self.version = version
        self.remoteVersion = remoteVersion
        self.remoteNewer = remoteNewer
        self.asOf = asOf
        self.address = address
        self.repositoryFolder = repositoryFolder
    }
}

/// Read-only git facts about a clone. Injected so the core never runs a process.
public protocol GitInfoReading: Sendable {
    /// The commit `HEAD` names, or nil.
    func head(of directory: String) -> String?
    /// The upstream of the checked-out branch as of the last fetch, or nil when it cannot be told.
    func upstream(of directory: String) -> UpstreamState?
}

/// What a clone's upstream was at the last fetch.
public struct UpstreamState: Equatable, Sendable {
    /// The commit the upstream names; the clone holds it.
    public let commit: String
    /// How many commits it has that `HEAD` lacks.
    public let ahead: Int

    public init(commit: String, ahead: Int) {
        self.commit = commit
        self.ahead = ahead
    }
}

/// Finds local copies of a repository from records already on the machine.
public protocol LocalCopyLocating: Sendable {
    /// Every installed plugin of the repository; when there is none, the first
    /// matching clone under the listed roots; otherwise empty.
    func copies(ofRepo repo: RepoID) -> [LocalCopy]
    /// The installed plugin `<plugin>@<marketplace>`, when `copies(ofRepo:)` would list it
    /// for its source repository; a plugin whose source repository is unknown is nil.
    func installedPlugin(name: String, marketplace: String) -> LocalCopy?
    /// The first matching clone of the repository under the listed roots.
    func clone(ofRepo repo: RepoID) -> LocalCopy?
}

/// The locator over Claude Code's local plugin records and the user's clone roots.
public struct LocalCopyLocator: LocalCopyLocating {
    /// The Claude Code configuration directory, or nil when none can be placed: no
    /// installed plugin is found then, rather than records of another configuration.
    public let claudeDir: String?
    public let cloneRootsFile: String
    public let home: String
    public let git: GitInfoReading
    /// More entries than this in a clone's `.git` and git is not run for it.
    public let gitEntryLimit: Int

    public init(claudeDir: String?, cloneRootsFile: String, home: String, git: GitInfoReading,
                gitEntryLimit: Int = 100_000) {
        self.claudeDir = claudeDir
        self.cloneRootsFile = cloneRootsFile
        self.home = home
        self.git = git
        self.gitEntryLimit = gitEntryLimit
    }

    /// The locator for this machine: `$CLAUDE_CONFIG_DIR` when it is an absolute path,
    /// `~/.claude` when it is not set or is empty, and no plugin records at all for any other
    /// value; `$XDG_CONFIG_HOME/livedocs/clone-roots` (else `~/.config/livedocs/clone-roots`).
    public static func standard(git: GitInfoReading,
                                environment: [String: String] = ProcessInfo.processInfo.environment) -> LocalCopyLocator {
        let home = environment["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
        let absolute = { (s: String) in s.utf8.first == UInt8(ascii: "/") ? s : nil }
        // a relative value names a configuration this process cannot place: no records are
        // read, rather than the default configuration's in its place
        let claudeVar = environment["CLAUDE_CONFIG_DIR"] ?? ""
        let claude: String? = claudeVar.isEmpty ? home + "/.claude" : absolute(claudeVar)
        let config = environment["XDG_CONFIG_HOME"].flatMap(absolute) ?? home + "/.config"
        return LocalCopyLocator(claudeDir: claude, cloneRootsFile: config + "/livedocs/clone-roots", home: home, git: git)
    }

    public func copies(ofRepo repo: RepoID) -> [LocalCopy] {
        let plugins = installedPlugins().filter { $0.repo.sameRepo(as: repo) }.map(\.copy)
        if !plugins.isEmpty { return plugins }
        return clone(ofRepo: repo).map { [$0] } ?? []
    }

    public func installedPlugin(name: String, marketplace: String) -> LocalCopy? {
        installedPlugins().first { $0.key == "\(name)@\(marketplace)" }?.copy
    }

    public func clone(ofRepo repo: RepoID) -> LocalCopy? {
        for (dir, root) in cloneCandidates() {
            // read through the real path validated when the clone was found, then make
            // sure the listed path still resolves to it
            guard let bytes = LocalPath.readRegularFileBytes(root + "/.git/config", maxBytes: 1_000_000),
                  let config = GitConfig.parse(bytes: bytes), let origin = GitConfig.originURL(config),
                  let found = RepoID.fromGitHubURL(origin), found.sameRepo(as: repo),
                  let again = LocalPath.real(dir), LocalPath.same(again, root) else { continue }
            // A clone that is the home directory or contains it is never used: listing
            // `~` must not make the whole home readable.
            // A home whose path holds a NUL names nothing a system call can see: no clone is
            // used, and the path reaches no file-system call.
            if LocalPath.hasNUL(home) { continue }
            let realHome = LocalPath.real(home)
            // no real path: only a home known to be missing lets clones through; any other
            // failure (a directory on the way that cannot be searched) is not knowing
            if realHome == nil && !LocalPath.isKnownMissing(home) { continue }
            if let realHome, LocalPath.isInside(realHome, root: root) { continue }
            // git runs only on the clone's own data: not for a partial clone (it may fetch
            // missing objects), nor when the config includes other files, the object store
            // borrows from another one, or `commondir` points at another repository's data.
            // Version and remote state then stay unknown.
            let ownData = !GitConfig.isPartialClone(config) && !GitConfig.hasInclude(config)
                && !FileManager.default.fileExists(atPath: root + "/.git/objects/info/alternates")
                && !FileManager.default.fileExists(atPath: root + "/.git/objects/info/http-alternates")
                && !FileManager.default.fileExists(atPath: root + "/.git/commondir")
                && !GitConfig.hasWorktreeConfig(config)
                && !FileManager.default.fileExists(atPath: root + "/.git/config.worktree")
                && !LocalPath.hasLinkUnreadableOrTooMany(root + "/.git", limit: gitEntryLimit)
            let upstream = ownData ? git.upstream(of: root) : nil
            return LocalCopy(kind: .clone, copy: root, root: root, version: ownData ? git.head(of: root) : nil,
                             remoteVersion: upstream?.commit, remoteNewer: upstream.map { $0.ahead > 0 }, asOf: "last fetch",
                             address: "\(LocalCopyReader.cloneScheme)\(repo.owner)/\(repo.name)/", repositoryFolder: "")
        }
        return nil
    }

    // MARK: - Installed plugins (Claude Code's local records; any surprise → no copy)

    private struct Installed {
        let key: String
        let repo: RepoID
        let copy: LocalCopy
    }

    /// Every installed plugin whose source repository the marketplace records give and
    /// whose one install directory exists inside the plugin cache, in key order. Records
    /// that are missing or not in the expected shape yield nothing.
    private func installedPlugins() -> [Installed] {
        guard let claudeDir else { return [] }
        let pluginsDir = claudeDir + "/plugins"
        guard let installed = LocalPath.json(pluginsDir + "/installed_plugins.json") as? [String: Any],
              let entries = installed["plugins"] as? [String: Any],
              let cacheRoot = LocalPath.real(pluginsDir + "/cache") else { return [] }
        let known = LocalPath.json(pluginsDir + "/known_marketplaces.json") as? [String: Any] ?? [:]
        var out: [Installed] = []
        for key in entries.keys.sorted() {
            let parts = key.split(separator: "@", omittingEmptySubsequences: false).map(String.init)
            // both parts must be usable in a `local+plugin://` address
            guard parts.count == 2, RepoID.isValidPart(parts[0]), RepoID.isValidPart(parts[1]),
                  let records = entries[key] as? [[String: Any]] else { continue }
            let (name, market) = (parts[0], parts[1])
            // Several installations in different directories: which one Claude Code uses
            // depends on the project, which the records do not say in a published format.
            // (compared byte for byte; versions must agree when several records share it)
            let dirs = Set(records.enumerated().map { i, r in
                Array(((r["installPath"] as? String).flatMap(LocalPath.real) ?? "unresolved #\(i)").utf8)
            })
            let versions = Set(records.map { ($0["version"] as? String) ?? "" })
            guard dirs.count == 1, let rootBytes = dirs.first, versions.count == 1,
                  let version = versions.first, !version.isEmpty else { continue }
            let root = String(decoding: rootBytes, as: UTF8.self)
            guard // strictly inside: the cache directory itself is no plugin's install directory
                  !LocalPath.same(root, cacheRoot), LocalPath.isInside(root, root: cacheRoot), LocalPath.isDirectory(root),
                  let listing = marketplaceEntry(plugin: name, marketplace: market, known: known),
                  let repo = listing.repo else { continue }
            let remote = listing.version
            let newer: Bool? = {
                guard let r = remote, let order = DottedVersion.compare(r, version) else { return nil }
                return order > 0
            }()
            let copy = LocalCopy(kind: .plugin, copy: key, root: root, version: version, remoteVersion: remote,
                                 remoteNewer: newer, asOf: "last marketplace update",
                                 address: "\(LocalCopyReader.pluginScheme)\(key)/", repositoryFolder: listing.folder)
            out.append(Installed(key: key, repo: repo, copy: copy))
        }
        return out
    }

    /// The marketplace's own listing of a plugin: the repository the plugin comes from, the
    /// folder of it that the plugin is, and the version the marketplace gives for it.
    private func marketplaceEntry(plugin: String, marketplace: String,
                                  known: [String: Any]) -> (repo: RepoID?, folder: String?, version: String?)? {
        guard let market = known[marketplace] as? [String: Any],
              let location = market["installLocation"] as? String,
              let manifest = LocalPath.json(location + "/.claude-plugin/marketplace.json") as? [String: Any],
              let plugins = manifest["plugins"] as? [[String: Any]],
              // a name listed more than once does not say which source is meant
              case let named = plugins.filter({ ($0["name"] as? String) == plugin }), named.count == 1,
              let entry = named.first else { return nil }
        let marketRepo = repoOf(source: market["source"], urlKinds: ["git"])
        let repo: RepoID?, folder: String?
        if let rel = entry["source"] as? String {
            // only `.` and `./…` are paths inside the marketplace's repository
            repo = (rel == "." || rel.utf8.starts(with: "./".utf8)) ? marketRepo : nil   // by bytes
            // with either of these set, the path does not start at the repository's top
            let moved = (market["source"] as? [String: Any])?["path"] != nil
                || (manifest["metadata"] as? [String: Any])?["pluginRoot"] != nil
            folder = moved ? nil : Self.repositoryFolder(rel)
        } else {
            repo = repoOf(source: entry["source"], urlKinds: ["url", "git-subdir"])
            let source = entry["source"] as? [String: Any], path = source?["path"]
            folder = (source?["source"] as? String) == "git-subdir" ? (path as? String).flatMap(Self.repositoryFolder)
                : path == nil ? "" : nil
        }
        return (repo, folder, entry["version"] as? String)
    }

    /// A path from a repository's top, without `./` and slashes around it; nil when it leaves
    /// the repository or cannot be shown as written.
    private static func repositoryFolder(_ path: String) -> String? {
        let parts = path.unicodeScalars.split(separator: "/").map { String($0) }.filter { $0 != "." }
        let folder = parts.joined(separator: "/")
        guard !path.utf8.starts(with: "/".utf8), !parts.contains(".."), LocalPath.showsAsWritten(folder) else { return nil }
        return folder
    }

    /// A source object's repository: `{"source": "github", "repo": "o/n"}`, or a source
    /// whose kind is one of `urlKinds` with a GitHub `url`. Any other object has none.
    private func repoOf(source: Any?, urlKinds: Set<String>) -> RepoID? {
        guard let s = source as? [String: Any], let kind = s["source"] as? String else { return nil }
        if kind == "github" { return (s["repo"] as? String).flatMap(RepoID.init(parsing:)) }
        if urlKinds.contains(kind) { return (s["url"] as? String).flatMap(RepoID.fromGitHubURL) }
        return nil
    }

    // MARK: - Clones under the listed roots

    /// Each listed directory that is a clone, else its direct subdirectories that are
    /// clones (hidden names included) and whose real path is a direct child of the listed
    /// directory's, in file order then name order. A clone has a `.git` directory that is
    /// not a symbolic link. No file → nothing.
    private func cloneCandidates() -> [(path: String, real: String)] {
        guard !LocalPath.hasNUL(cloneRootsFile),
              let text = try? String(contentsOfFile: cloneRootsFile, encoding: .utf8) else { return [] }
        var out: [(path: String, real: String)] = []
        // a line ends at a line feed (a carriage return right before it is dropped); every
        // other character, U+2028 included, belongs to the line
        let lines = text.components(separatedBy: "\n")
        for (index, raw) in lines.enumerated() {
            // used as written: spaces and tabs can be part of a folder's name
            // only a CR right before a line feed is dropped (the last piece has no line feed)
            var line = raw.hasSuffix("\r") && index < lines.count - 1 ? String(raw.dropLast()) : raw
            // judged by bytes: a name starting with a combining mark joins the Character before it
            if line.allSatisfy({ $0 == " " || $0 == "\t" }) || line.utf8.first == UInt8(ascii: "#") { continue }
            // a NUL would end the path early in every system call: such a line names nothing
            if LocalPath.hasNUL(line) { continue }
            if line.utf8.starts(with: "~/".utf8) {   // `~` alone is not expanded
                line = home + String(decoding: Array(line.utf8.dropFirst(1)), as: UTF8.self)
            }
            guard line.utf8.first == UInt8(ascii: "/") else { continue }
            while line.count > 1 && line.hasSuffix("/") { line.removeLast() }
            guard let listedReal = LocalPath.real(line) else { continue }
            if LocalPath.isRealDirectory(listedReal + "/.git") {
                out.append((line, listedReal))
                continue
            }
            let children = (try? FileManager.default.contentsOfDirectory(atPath: line)) ?? []
            for child in LocalPath.byteSorted(children) {
                let dir = line + "/" + child
                // a symbolic link in the listed directory never leads to a clone elsewhere
                guard let childReal = LocalPath.real(dir),
                      LocalPath.same((childReal as NSString).deletingLastPathComponent, listedReal),
                      LocalPath.isRealDirectory(childReal + "/.git") else { continue }
                out.append((dir, childReal))
            }
        }
        return out
    }
}

/// Dot-separated numeric versions: `0.10.0` > `0.9.0`. Anything else is not comparable.
enum DottedVersion {
    /// >0 when a > b, 0 when equal, <0 when a < b; nil when either is not dotted numbers.
    static func compare(_ a: String, _ b: String) -> Int? {
        guard let x = parts(a), let y = parts(b) else { return nil }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : [], r = i < y.count ? y[i] : []
            // without leading zeros, more digits is the larger number; equal lengths compare digit by digit
            if l.count != r.count { return l.count > r.count ? 1 : -1 }
            if l != r { return l.lexicographicallyPrecedes(r) ? -1 : 1 }
        }
        return 0
    }

    /// The digits of each part without leading zeros (zero is no digits), so that a part
    /// of any length compares by its value without converting it to a bounded integer.
    private static func parts(_ s: String) -> [[UInt8]]? {
        let comps = s.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard !comps.isEmpty else { return nil }
        var out: [[UInt8]] = []
        for c in comps {
            guard !c.isEmpty, c.allSatisfy({ $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }) else { return nil }
            out.append(Array(c.drop { $0 == UInt8(ascii: "0") }))
        }
        return out
    }
}

/// Small file-system helpers. `real` is realpath(3): every symbolic link resolved.
enum LocalPath {
    /// The path the bytes spell, or nil when they are not valid UTF-8: a lossy decode would
    /// replace bytes and name another path than the one checked.
    static func string(fromPathBytes bytes: [UInt8]) -> String? {
        let text = String(decoding: bytes, as: UTF8.self)
        return Array(text.utf8) == bytes ? text : nil
    }

    static func string(fromCString p: UnsafePointer<CChar>) -> String? {
        string(fromPathBytes: Array(UnsafeBufferPointer(start: p, count: strlen(p))).map { UInt8(bitPattern: $0) })
    }

    /// Whether an entry on the path is known not to exist: `lstat` fails with `ENOENT` or
    /// `ENOTDIR`. Any other failure, or success, is not knowing that.
    static func isKnownMissing(_ path: String) -> Bool {
        guard !hasNUL(path) else { return false }
        var st = stat()
        if lstat(path, &st) == 0 { return false }
        return errno == ENOENT || errno == ENOTDIR
    }

    /// Names in the order of their UTF-8 bytes. Compared as Swift strings, two spellings of
    /// one name (precomposed and decomposed) are equal and other names order differently.
    static func byteSorted(_ names: [String]) -> [String] {
        names.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    /// A NUL would end the path early in every system call: such a path names nothing.
    static func hasNUL(_ path: String) -> Bool { path.utf8.contains(0) }

    static func real(_ path: String) -> String? {
        guard !hasNUL(path), let p = realpath(path, nil) else { return nil }
        defer { free(p) }
        return string(fromCString: p)
    }

    /// `path` is `root` or lies under it, compared byte for byte: two spellings that are
    /// Unicode-equivalent but different bytes can be two different directories on disk.
    static func isInside(_ path: String, root: String) -> Bool {
        let p = Array(path.utf8), r = Array(root.utf8)
        if p == r { return true }
        let prefix = r.last == UInt8(ascii: "/") ? r : r + [UInt8(ascii: "/")]
        return p.count >= prefix.count && Array(p[..<prefix.count]) == prefix
    }

    /// Byte-for-byte equality of two paths.
    static func same(_ a: String, _ b: String) -> Bool { a.utf8.elementsEqual(b.utf8) }

    /// Whether a name reads the same in the output: no control character or line separator,
    /// and nothing the text sanitizing would change.
    static func showsAsWritten(_ name: String) -> Bool {
        !name.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F || $0.value == 0x2028 || $0.value == 0x2029 }
            && TextSanitize.forModel(name) == name
    }

    /// The part of `path` after `root` (which `path` is inside), by bytes.
    static func relative(_ path: String, root: String) -> String {
        String(decoding: Array(path.utf8).dropFirst(root.utf8.count), as: UTF8.self)
    }

    /// Whether the tree under `dir` holds a symbolic link, an entry this process cannot
    /// read or whose kind cannot be told, or more than `limit` entries (when it cannot be
    /// told, the answer is true). Links inside are not followed.
    static func hasLinkUnreadableOrTooMany(_ dir: String, limit: Int) -> Bool {
        final class Flag: @unchecked Sendable { var failed = false }
        let unreadable = Flag()
        guard let walk = FileManager.default.enumerator(at: URL(fileURLWithPath: dir),
                                                        includingPropertiesForKeys: [.isSymbolicLinkKey, .isReadableKey],
                                                        errorHandler: { _, _ in unreadable.failed = true; return false })
        else { return true }
        var count = 0
        for case let url as URL in walk {
            count += 1
            if count > limit { return true }
            guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isReadableKey]),
                  values.isSymbolicLink == false, values.isReadable == true else { return true }
        }
        return unreadable.failed   // a part that could not be read cannot be told free of links
    }

    static func isDirectory(_ path: String) -> Bool {
        guard !hasNUL(path) else { return false }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    static func json(_ path: String) -> Any? {
        guard !hasNUL(path), let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// A directory that is not a symbolic link (lstat).
    static func isRealDirectory(_ path: String) -> Bool {
        guard !hasNUL(path) else { return false }
        var st = stat()
        return lstat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }

    /// Open `path` for reading without following a symbolic link in its last component
    /// and without waiting on a special file; -1 with errno set when it cannot be opened.
    static func openNoFollow(_ path: String) -> Int32 {
        guard !hasNUL(path) else { errno = EINVAL; return -1 }
        return open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    }

    /// The path the open file `fd` has now, as the kernel names it.
    static func path(ofOpenFile fd: Int32) -> String? {
        #if canImport(Darwin)
        var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &buf) != -1 else { return nil }
        return buf.withUnsafeBufferPointer { string(fromCString: $0.baseAddress!) }
        #else
        return real("/proc/self/fd/\(fd)")
        #endif
    }

    /// Up to `limit` bytes of the open file `fd`, read until end of file or the limit.
    static func readAll(fd: Int32, limit: Int) -> Data? {
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        var data = Data()
        while data.count < limit {
            // nil or empty is the end of the file; only a thrown error is a failed read
            let chunk: Data?
            do { chunk = try handle.read(upToCount: limit - data.count) } catch { return nil }
            guard let chunk, !chunk.isEmpty else { break }
            data.append(chunk)
        }
        return data
    }

    /// The text of a regular file of at most `maxBytes`, opened without following a
    /// symbolic link in its last component; nil for anything else.
    /// The bytes of a regular file of at most `maxBytes`, opened without following a
    /// symbolic link in its last component; nil for anything else.
    static func readRegularFileBytes(_ path: String, maxBytes: Int) -> [UInt8]? {
        let fd = openNoFollow(path)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG,
              let data = readAll(fd: fd, limit: maxBytes + 1), data.count <= maxBytes else { return nil }
        return [UInt8](data)
    }
}

public enum LocalCopyError: Error, Equatable, LocalizedError {
    case malformedAddress(String)
    case copyNotFound(String)
    case outsideRoot(String)
    case notFound(String)
    case tooLarge(String)
    case notUTF8(String)
    case hiddenPath(String)
    case notRegular(String)

    public var errorDescription: String? {
        switch self {
        case .malformedAddress(let a): return "Not a local-copy address: \(a)"
        case .copyNotFound(let a): return "No local copy found for \(a)"
        case .outsideRoot(let a): return "Refusing to read outside the local copy: \(a)"
        case .notFound(let a): return "No such file in the local copy: \(a)"
        case .tooLarge(let a): return "File exceeds the \(LocalCopyReader.maxFileBytes)-byte limit: \(a)"
        case .notUTF8(let a): return "Not a UTF-8 text file: \(a)"
        case .hiddenPath(let a): return "Refusing to read a hidden path (a component starting with '.'): \(a)"
        case .notRegular(let a): return "Not a regular file or a directory: \(a)"
        }
    }
}

/// Reads a file or lists a directory of a local copy, never outside its root.
public enum LocalCopyReader {
    public static let pluginScheme = "local+plugin://"
    public static let cloneScheme = "local+clone://"
    public static let maxFileBytes = 10_000_000
    public static let maxListing = 500

    public static func isLocalAddress(_ s: String) -> Bool {
        s.utf8.starts(with: pluginScheme.utf8) || s.utf8.starts(with: cloneScheme.utf8)
    }

    /// Locate the address's copy again, then read the file (sanitized, truncated to
    /// `maxBytes`) or list the directory the path names. Nothing outside the copy's
    /// root is read.
    public static func read(address: String, locator: LocalCopyLocating, maxBytes: Int) throws -> String {
        try read(address: address, locator: locator, maxBytes: maxBytes, afterResolving: { _ in })
    }

    /// `read`, with `afterResolving` run on the resolved path before it is opened: a seam
    /// for tests that change the file system between the check and the open.
    /// `resolve` and `openedPath` are the two places a path comes back from the system and
    /// is decoded; tests inject a decoder that fails to see the request refused.
    static func read(address: String, locator: LocalCopyLocating, maxBytes: Int,
                     afterResolving: (String) throws -> Void,
                     resolve: (String) -> String? = LocalPath.real,
                     openedPath: (Int32) -> String? = LocalPath.path(ofOpenFile:),
                     readEntry: (UnsafeMutablePointer<DIR>) -> UnsafeMutablePointer<dirent>? = { readdir($0) }) throws -> String {
        // a NUL is refused before any copy is looked up
        if LocalPath.hasNUL(address) { throw LocalCopyError.malformedAddress(address) }
        let (copy, path) = try locate(address: address, locator: locator)
        if path.utf8.first == UInt8(ascii: "/") { throw LocalCopyError.outsideRoot(address) }
        // Hidden components (`.git`, `.env`, …) are never read: a clone's `.git/config`
        // can hold credentials in a remote URL.
        if hasHiddenComponent(path) { throw LocalCopyError.hiddenPath(address) }
        let joined = path.isEmpty ? copy.root : copy.root + "/" + path
        guard let target = resolve(joined) else {
            // A path that does not resolve may still name something outside (a dangling
            // link, `..`): call it outside when its lexical form leaves the root.
            let standardized = (joined as NSString).standardizingPath
            throw LocalPath.isInside(standardized, root: copy.root)
                ? LocalCopyError.notFound(address) : LocalCopyError.outsideRoot(address)
        }
        guard LocalPath.isInside(target, root: copy.root) else { throw LocalCopyError.outsideRoot(address) }
        if hasHiddenComponent(LocalPath.relative(target, root: copy.root)) { throw LocalCopyError.hiddenPath(address) }

        // The check and the read concern the same file: open the resolved path without
        // following a link in its last component, then check the path the open file has.
        try afterResolving(target)
        let fd = LocalPath.openNoFollow(target)
        guard fd >= 0 else {
            throw errno == ELOOP ? LocalCopyError.outsideRoot(address) : LocalCopyError.notFound(address)
        }
        defer { close(fd) }
        guard let opened = openedPath(fd), LocalPath.isInside(opened, root: copy.root) else {
            throw LocalCopyError.outsideRoot(address)
        }
        if hasHiddenComponent(LocalPath.relative(opened, root: copy.root)) { throw LocalCopyError.hiddenPath(address) }
        var st = stat()
        guard fstat(fd, &st) == 0 else { throw LocalCopyError.notFound(address) }

        switch st.st_mode & S_IFMT {
        case S_IFDIR:
            let all = try listing(of: fd, address: address, readEntry: readEntry)
            // a name holding a control character would read as two lines, or hide the notes below
            // only names that read back the same entry: none the sanitization would change
            let names = all.filter(LocalPath.showsAsWritten)
            let hidden = all.count - names.count
            var lines = Array(names.prefix(maxListing))
            if names.count > maxListing { lines.append("(\(names.count - maxListing) more entries not listed)") }
            if hidden == 1 { lines.append("(1 entry not listed: its name cannot be shown as written)") }
            if hidden > 1 { lines.append("(\(hidden) entries not listed: their names cannot be shown as written)") }
            return wholeLines(lines, maxBytes: maxBytes)
        case S_IFREG:
            if Int64(st.st_size) > Int64(maxFileBytes) { throw LocalCopyError.tooLarge(address) }
            guard let data = LocalPath.readAll(fd: fd, limit: maxFileBytes + 1) else { throw LocalCopyError.notFound(address) }
            if data.count > maxFileBytes { throw LocalCopyError.tooLarge(address) }
            guard let text = String(data: data, encoding: .utf8) else { throw LocalCopyError.notUTF8(address) }
            return TextSanitize.truncateUTF8(TextSanitize.forModel(text), maxBytes: maxBytes)
        default:
            throw LocalCopyError.notRegular(address)
        }
    }

    /// The lines joined, cut after a whole line when they would pass `maxBytes`, then the
    /// truncation note fetched content gets: a name is never cut in two. Every line is
    /// already unchanged by sanitizing (names) or plain ASCII (notes).
    static func wholeLines(_ lines: [String], maxBytes: Int) -> String {
        let cap = max(0, maxBytes)
        var out = "", used = 0, kept = 0
        for line in lines {
            let add = (kept == 0 ? 0 : 1) + line.utf8.count
            if used + add > cap { break }
            out += (kept == 0 ? "" : "\n") + line
            used += add; kept += 1
        }
        if kept < lines.count { out += TextSanitize.truncationNote(cap) }
        return out
    }

    /// The names in the open directory `fd`, sorted, without names starting with `.`; an
    /// entry that is a directory itself gets a trailing `/` (a symbolic link is not followed).
    private static func listing(of fd: Int32, address: String,
                                readEntry: (UnsafeMutablePointer<DIR>) -> UnsafeMutablePointer<dirent>?) throws -> [String] {
        let dirFD = dup(fd)
        guard dirFD >= 0, let dir = fdopendir(dirFD) else {
            if dirFD >= 0 { close(dirFD) }
            throw LocalCopyError.notFound(address)
        }
        defer { closedir(dir) }
        var names: [String] = []
        while true {
            errno = 0
            guard let entry = readEntry(dir) else {
                // nil is the end of the directory only when no error was set: a listing read in
                // part is not returned
                if errno != 0 { throw LocalCopyError.notFound(address) }
                break
            }
            var raw = entry.pointee.d_name
            // a name that is not valid UTF-8 would not read back: it is counted, not listed
            guard let name = withUnsafeBytes(of: &raw, { String(validatingCString: $0.bindMemory(to: CChar.self).baseAddress!) }) else {
                names.append("\u{0}")   // stands for an entry that cannot be shown; filtered out and counted below
                continue
            }
            if name.utf8.first == UInt8(ascii: ".") { continue }
            var st = stat()
            // a kind that cannot be told is not guessed: the entry is counted, not listed
            guard fstatat(fd, name, &st, AT_SYMLINK_NOFOLLOW) == 0 else { names.append("\u{0}"); continue }
            names.append((st.st_mode & S_IFMT) == S_IFDIR ? name + "/" : name)
        }
        return LocalPath.byteSorted(names)
    }

    /// Whether any `/`-separated component has `.` as its first byte (`.` and `..`
    /// included). Bytes, not Swift characters: `.` followed by a combining mark is one
    /// Character that does not start with ".", yet the file name starts with a dot.
    static func hasHiddenComponent(_ path: String) -> Bool {
        path.utf8.split(separator: UInt8(ascii: "/")).contains { $0.first == UInt8(ascii: ".") }
    }

    /// The copy an address names and the path after its prefix. The address is cut at
    /// `/` bytes (0x2F), not at Swift characters: a name that starts with a combining mark
    /// forms one Character with the `/` before it.
    static func locate(address: String, locator: LocalCopyLocating) throws -> (LocalCopy, String) {
        let bytes = Array(address.utf8)
        let slash = UInt8(ascii: "/")
        func text(_ b: ArraySlice<UInt8>) -> String { String(decoding: b, as: UTF8.self) }
        if bytes.starts(with: pluginScheme.utf8) {
            let rest = bytes[pluginScheme.utf8.count...]
            // the first `/` ends the copy part; the root is that `/` and an empty path
            guard let cut = rest.firstIndex(of: slash) else { throw LocalCopyError.malformedAddress(address) }
            let id = text(rest[..<cut]).split(separator: "@", omittingEmptySubsequences: false).map(String.init)
            guard id.count == 2, RepoID.isValidPart(id[0]), RepoID.isValidPart(id[1]) else {
                throw LocalCopyError.malformedAddress(address)
            }
            let path = text(rest[(cut + 1)...])
            guard let copy = locator.installedPlugin(name: id[0], marketplace: id[1]) else {
                throw LocalCopyError.copyNotFound(address)
            }
            return (copy, path)
        }
        if bytes.starts(with: cloneScheme.utf8) {
            let parts = bytes[cloneScheme.utf8.count...].split(separator: slash, maxSplits: 2,
                                                                omittingEmptySubsequences: false).map(text)
            // the second `/` ends the copy part
            guard parts.count == 3, let repo = RepoID(owner: parts[0], name: parts[1]) else {
                throw LocalCopyError.malformedAddress(address)
            }
            guard let copy = locator.clone(ofRepo: repo) else { throw LocalCopyError.copyNotFound(address) }
            return (copy, parts[2])
        }
        throw LocalCopyError.malformedAddress(address)
    }
}

/// One line for a local-copy source's title: which copy, which version, and the remote
/// as of the last sync.
enum LocalCopySummary {
    static func title(_ c: LocalCopy) -> String {
        let what = c.kind == .plugin ? "Installed plugin \(c.copy)" : "Clone"
        let version = c.version.map { " at \($0)" } ?? ""
        let remote: String
        switch c.remoteNewer {
        case .some(true): remote = "the remote is newer as of the \(c.asOf)" + (c.remoteVersion.map { " (\($0))" } ?? "")
        case .some(false): remote = "not behind the remote as of the \(c.asOf)"
        case .none: remote = "remote state unknown"
        }
        return "Local copy — \(what)\(version); \(remote)"
    }
}

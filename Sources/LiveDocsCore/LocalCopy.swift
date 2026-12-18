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

    /// The repository a GitHub remote URL names, in https, `git@github.com:` or
    /// `ssh://` form, with or without `.git`. Any other host is nil.
    public static func fromGitHubURL(_ url: String) -> RepoID? {
        let s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        var rest: Substring
        if s.lowercased().hasPrefix("git@github.com:") {
            rest = s.dropFirst("git@github.com:".count)
        } else if let scheme = s.range(of: "://") {
            var after = s[scheme.upperBound...]
            // drop userinfo (`git@`, `user:token@`) before the host
            if let slash = after.firstIndex(of: "/"), let at = after[..<slash].lastIndex(of: "@") {
                after = after[after.index(after: at)...]
            }
            guard let slash = after.firstIndex(of: "/") else { return nil }
            var host = after[..<slash].lowercased()
            if let colon = host.firstIndex(of: ":") { host = String(host[..<colon]) }
            guard host == "github.com" || host == "www.github.com" else { return nil }
            rest = after[after.index(after: slash)...]
        } else {
            return nil
        }
        while rest.hasSuffix("/") { rest = rest.dropLast() }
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
    /// The remote's version as of the last sync, when known.
    public let remoteVersion: String?
    /// true / false when known; nil when it cannot be determined (never "not newer").
    public let remoteNewer: Bool?
    /// What "the last sync" was: `last marketplace update` or `last fetch`.
    public let asOf: String
    /// The address `fetch_docs` takes for the copy's root.
    public let address: String

    public init(kind: Kind, copy: String, root: String, version: String?, remoteVersion: String?,
                remoteNewer: Bool?, asOf: String, address: String) {
        self.kind = kind
        self.copy = copy
        self.root = root
        self.version = version
        self.remoteVersion = remoteVersion
        self.remoteNewer = remoteNewer
        self.asOf = asOf
        self.address = address
    }
}

/// Read-only git facts about a clone. Injected so the core never runs a process.
public protocol GitInfoReading: Sendable {
    /// The commit `HEAD` names, or nil.
    func head(of directory: String) -> String?
    /// `git rev-list --count HEAD..@{upstream}`, or nil when it fails (no upstream).
    func commitsBehindUpstream(of directory: String) -> Int?
}

/// Finds local copies of a repository from records already on the machine.
public protocol LocalCopyLocating: Sendable {
    /// Every installed plugin of the repository; when there is none, the first
    /// matching clone under the listed roots; otherwise empty.
    func copies(ofRepo repo: RepoID) -> [LocalCopy]
    /// The installed plugin `<plugin>@<marketplace>`, whatever repository it is from.
    func installedPlugin(name: String, marketplace: String) -> LocalCopy?
    /// The first matching clone of the repository under the listed roots.
    func clone(ofRepo repo: RepoID) -> LocalCopy?
}

/// The locator over Claude Code's local plugin records and the user's clone roots.
public struct LocalCopyLocator: LocalCopyLocating {
    public let claudeDir: String
    public let cloneRootsFile: String
    public let home: String
    public let git: GitInfoReading

    public init(claudeDir: String, cloneRootsFile: String, home: String, git: GitInfoReading) {
        self.claudeDir = claudeDir
        self.cloneRootsFile = cloneRootsFile
        self.home = home
        self.git = git
    }

    /// The locator for this machine: `$CLAUDE_CONFIG_DIR` (else `~/.claude`) and
    /// `$XDG_CONFIG_HOME/livedocs/clone-roots` (else `~/.config/livedocs/clone-roots`).
    public static func standard(git: GitInfoReading,
                                environment: [String: String] = ProcessInfo.processInfo.environment) -> LocalCopyLocator {
        let home = environment["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
        let claude = environment["CLAUDE_CONFIG_DIR"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? home + "/.claude"
        let config = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? home + "/.config"
        return LocalCopyLocator(claudeDir: claude, cloneRootsFile: config + "/livedocs/clone-roots", home: home, git: git)
    }

    public func copies(ofRepo repo: RepoID) -> [LocalCopy] {
        let plugins = installedPlugins().filter { $0.repo.map { $0.sameRepo(as: repo) } ?? false }.map(\.copy)
        if !plugins.isEmpty { return plugins }
        return clone(ofRepo: repo).map { [$0] } ?? []
    }

    public func installedPlugin(name: String, marketplace: String) -> LocalCopy? {
        installedPlugins().first { $0.key == "\(name)@\(marketplace)" }?.copy
    }

    public func clone(ofRepo repo: RepoID) -> LocalCopy? {
        for dir in cloneCandidates() {
            guard let origin = originURL(of: dir), let found = RepoID.fromGitHubURL(origin),
                  found.sameRepo(as: repo), let root = LocalPath.real(dir) else { continue }
            // A clone that is the home directory or contains it is never used: listing
            // `~` must not make the whole home readable.
            if let realHome = LocalPath.real(home), LocalPath.isInside(realHome, root: root) { continue }
            let behind = git.commitsBehindUpstream(of: dir)
            return LocalCopy(kind: .clone, copy: dir, root: root, version: git.head(of: dir),
                             remoteVersion: nil, remoteNewer: behind.map { $0 > 0 }, asOf: "last fetch",
                             address: "\(LocalCopyReader.cloneScheme)\(repo.owner)/\(repo.name)/")
        }
        return nil
    }

    // MARK: - Installed plugins (Claude Code's local records; any surprise → no copy)

    private struct Installed {
        let key: String
        let repo: RepoID?
        let copy: LocalCopy
    }

    /// Every installed plugin whose install directory exists inside the plugin cache,
    /// in key order. Records that are missing or not in the expected shape yield nothing.
    private func installedPlugins() -> [Installed] {
        let pluginsDir = claudeDir + "/plugins"
        guard let installed = LocalPath.json(pluginsDir + "/installed_plugins.json") as? [String: Any],
              let entries = installed["plugins"] as? [String: Any],
              let cacheRoot = LocalPath.real(pluginsDir + "/cache") else { return [] }
        let known = LocalPath.json(pluginsDir + "/known_marketplaces.json") as? [String: Any] ?? [:]
        var out: [Installed] = []
        for key in entries.keys.sorted() {
            let parts = key.split(separator: "@", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty,
                  let records = entries[key] as? [[String: Any]] else { continue }
            let (name, market) = (parts[0], parts[1])
            guard let record = records.first(where: { r in
                      guard let path = r["installPath"] as? String, let real = LocalPath.real(path) else { return false }
                      // strictly inside: the cache directory itself is no plugin's install directory
                      return real != cacheRoot && LocalPath.isInside(real, root: cacheRoot)
                  }),
                  let path = record["installPath"] as? String, let root = LocalPath.real(path),
                  LocalPath.isDirectory(root) else { continue }
            let version = record["version"] as? String
            let listing = marketplaceEntry(plugin: name, marketplace: market, known: known)
            let remote = listing?.version
            let newer: Bool? = {
                guard let v = version, let r = remote, let order = DottedVersion.compare(r, v) else { return nil }
                return order > 0
            }()
            let copy = LocalCopy(kind: .plugin, copy: key, root: root, version: version, remoteVersion: remote,
                                 remoteNewer: newer, asOf: "last marketplace update",
                                 address: "\(LocalCopyReader.pluginScheme)\(key)/")
            out.append(Installed(key: key, repo: listing?.repo, copy: copy))
        }
        return out
    }

    /// The marketplace's own listing of a plugin: the repository the plugin comes from
    /// and the version the marketplace gives for it.
    private func marketplaceEntry(plugin: String, marketplace: String,
                                  known: [String: Any]) -> (repo: RepoID?, version: String?)? {
        guard let market = known[marketplace] as? [String: Any],
              let location = market["installLocation"] as? String,
              let manifest = LocalPath.json(location + "/.claude-plugin/marketplace.json") as? [String: Any],
              let plugins = manifest["plugins"] as? [[String: Any]],
              let entry = plugins.first(where: { ($0["name"] as? String) == plugin }) else { return nil }
        let marketRepo = repoOf(source: market["source"])
        let repo: RepoID?
        if let rel = entry["source"] as? String {
            repo = rel.hasPrefix(".") ? marketRepo : nil
        } else {
            repo = repoOf(source: entry["source"])
        }
        return (repo, entry["version"] as? String)
    }

    /// `{"source": "github", "repo": "o/n"}`, or a `git` / `url` source whose URL is on github.com.
    private func repoOf(source: Any?) -> RepoID? {
        guard let s = source as? [String: Any] else { return nil }
        if (s["source"] as? String) == "github", let repo = s["repo"] as? String { return RepoID(parsing: repo) }
        if let url = s["url"] as? String { return RepoID.fromGitHubURL(url) }
        return nil
    }

    // MARK: - Clones under the listed roots

    /// Each listed directory that is a clone, else its direct subdirectories that are
    /// clones, in file order then name order. No file → nothing.
    private func cloneCandidates() -> [String] {
        guard let text = try? String(contentsOfFile: cloneRootsFile, encoding: .utf8) else { return [] }
        var out: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line == "~" { line = home } else if line.hasPrefix("~/") { line = home + line.dropFirst(1) }
            guard line.hasPrefix("/") else { continue }
            while line.count > 1 && line.hasSuffix("/") { line.removeLast() }
            if LocalPath.isDirectory(line + "/.git") {
                out.append(line)
                continue
            }
            let children = (try? FileManager.default.contentsOfDirectory(atPath: line)) ?? []
            for child in children.sorted() where !child.hasPrefix(".") {
                let dir = line + "/" + child
                if LocalPath.isDirectory(dir + "/.git") { out.append(dir) }
            }
        }
        return out
    }

    /// The `url` of `[remote "origin"]` in the clone's `.git/config`.
    private func originURL(of dir: String) -> String? {
        guard let text = try? String(contentsOfFile: dir + "/.git/config", encoding: .utf8) else { return nil }
        var inOrigin = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                inOrigin = line.replacingOccurrences(of: " ", with: "") == "[remote\"origin\"]"
                continue
            }
            guard inOrigin, let eq = line.firstIndex(of: "=") else { continue }
            if line[..<eq].trimmingCharacters(in: .whitespaces).lowercased() == "url" {
                return line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }
}

/// Dot-separated numeric versions: `0.10.0` > `0.9.0`. Anything else is not comparable.
enum DottedVersion {
    /// >0 when a > b, 0 when equal, <0 when a < b; nil when either is not dotted numbers.
    static func compare(_ a: String, _ b: String) -> Int? {
        guard let x = parts(a), let y = parts(b) else { return nil }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r ? 1 : -1 }
        }
        return 0
    }

    private static func parts(_ s: String) -> [Int]? {
        let comps = s.split(separator: ".", omittingEmptySubsequences: false)
        guard !comps.isEmpty else { return nil }
        var out: [Int] = []
        for c in comps {
            guard !c.isEmpty, c.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(c) else { return nil }
            out.append(n)
        }
        return out
    }
}

/// Small file-system helpers. `real` is realpath(3): every symbolic link resolved.
enum LocalPath {
    static func real(_ path: String) -> String? {
        guard let p = realpath(path, nil) else { return nil }
        defer { free(p) }
        return String(cString: p)
    }

    static func isInside(_ path: String, root: String) -> Bool {
        path == root || path.hasPrefix(root.hasSuffix("/") ? root : root + "/")
    }

    static func isDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    static func json(_ path: String) -> Any? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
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

    public var errorDescription: String? {
        switch self {
        case .malformedAddress(let a): return "Not a local-copy address: \(a)"
        case .copyNotFound(let a): return "No local copy found for \(a)"
        case .outsideRoot(let a): return "Refusing to read outside the local copy: \(a)"
        case .notFound(let a): return "No such file in the local copy: \(a)"
        case .tooLarge(let a): return "File exceeds the \(LocalCopyReader.maxFileBytes)-byte limit: \(a)"
        case .notUTF8(let a): return "Not a UTF-8 text file: \(a)"
        case .hiddenPath(let a): return "Refusing to read a hidden path (a component starting with '.'): \(a)"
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
        s.hasPrefix(pluginScheme) || s.hasPrefix(cloneScheme)
    }

    /// Locate the address's copy again, then read the file (sanitized, truncated to
    /// `maxBytes`) or list the directory the path names. Nothing outside the copy's
    /// root is read.
    public static func read(address: String, locator: LocalCopyLocating, maxBytes: Int) throws -> String {
        let (copy, path) = try locate(address: address, locator: locator)
        if path.hasPrefix("/") { throw LocalCopyError.outsideRoot(address) }
        // Hidden components (`.git`, `.env`, …) are never read: a clone's `.git/config`
        // can hold credentials in a remote URL.
        if hasHiddenComponent(path) { throw LocalCopyError.hiddenPath(address) }
        let joined = path.isEmpty ? copy.root : copy.root + "/" + path
        guard let target = LocalPath.real(joined) else {
            // A path that does not resolve may still name something outside (a dangling
            // link, `..`): call it outside when its lexical form leaves the root.
            let standardized = (joined as NSString).standardizingPath
            throw LocalPath.isInside(standardized, root: copy.root)
                ? LocalCopyError.notFound(address) : LocalCopyError.outsideRoot(address)
        }
        guard LocalPath.isInside(target, root: copy.root) else { throw LocalCopyError.outsideRoot(address) }
        if hasHiddenComponent(String(target.dropFirst(copy.root.count))) { throw LocalCopyError.hiddenPath(address) }

        if LocalPath.isDirectory(target) {
            let names = ((try? FileManager.default.contentsOfDirectory(atPath: target)) ?? [])
                .filter { !$0.hasPrefix(".") }
                .map { LocalPath.isDirectory(target + "/" + $0) ? $0 + "/" : $0 }
                .sorted()
            var lines = Array(names.prefix(maxListing))
            if names.count > maxListing { lines.append("(\(names.count - maxListing) more entries not listed)") }
            return TextSanitize.truncateUTF8(TextSanitize.forModel(lines.joined(separator: "\n")), maxBytes: maxBytes)
        }

        let size = (try? FileManager.default.attributesOfItem(atPath: target)[.size] as? NSNumber)?.intValue ?? 0
        if size > maxFileBytes { throw LocalCopyError.tooLarge(address) }
        guard let data = FileManager.default.contents(atPath: target) else { throw LocalCopyError.notFound(address) }
        if data.count > maxFileBytes { throw LocalCopyError.tooLarge(address) }
        guard let text = String(data: data, encoding: .utf8) else { throw LocalCopyError.notUTF8(address) }
        return TextSanitize.truncateUTF8(TextSanitize.forModel(text), maxBytes: maxBytes)
    }

    /// Whether any `/`-separated component starts with `.` (`.` and `..` included).
    static func hasHiddenComponent(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0.hasPrefix(".") }
    }

    /// The copy an address names and the path after its prefix.
    static func locate(address: String, locator: LocalCopyLocating) throws -> (LocalCopy, String) {
        if address.hasPrefix(pluginScheme) {
            let rest = address.dropFirst(pluginScheme.count)
            let slash = rest.firstIndex(of: "/") ?? rest.endIndex
            let id = rest[..<slash].split(separator: "@", omittingEmptySubsequences: false).map(String.init)
            guard id.count == 2, RepoID.isValidPart(id[0]), RepoID.isValidPart(id[1]) else {
                throw LocalCopyError.malformedAddress(address)
            }
            let path = slash < rest.endIndex ? String(rest[rest.index(after: slash)...]) : ""
            guard let copy = locator.installedPlugin(name: id[0], marketplace: id[1]) else {
                throw LocalCopyError.copyNotFound(address)
            }
            return (copy, path)
        }
        if address.hasPrefix(cloneScheme) {
            let parts = address.dropFirst(cloneScheme.count).split(separator: "/", maxSplits: 2,
                                                                   omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2, let repo = RepoID(owner: parts[0], name: parts[1]) else {
                throw LocalCopyError.malformedAddress(address)
            }
            guard let copy = locator.clone(ofRepo: repo) else { throw LocalCopyError.copyNotFound(address) }
            return (copy, parts.count == 3 ? parts[2] : "")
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

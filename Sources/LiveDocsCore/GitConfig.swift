import Foundation

/// A reader of git configuration files that follows git's syntax closely enough to
/// find a clone's `origin` url and tell whether it is a partial clone (#64): section
/// names and keys are case-insensitive, a quoted subsection is exact, values may be
/// quoted and escaped, `#` and `;` outside quotes start a comment, and a trailing `\`
/// continues a value on the next line. `include` directives are not followed.
enum GitConfig {
    struct Entry: Equatable {
        /// Lower-cased section name.
        let section: String
        /// The subsection: exact when quoted, lower-cased in the old `[section.sub]` form.
        let subsection: String?
        /// Lower-cased key.
        let key: String
        /// nil for a key written without `=` (git reads it as true).
        let value: String?
    }

    /// Every entry in file order, or nil when the text is not valid git configuration.
    static func parse(_ text: String) -> [Entry]? { parse(bytes: Array(text.utf8)) }

    /// As git reads a config: bytes, not text. Each byte stands for itself (bytes outside
    /// ASCII, in a comment written in another encoding for one, do not make the file
    /// invalid); a leading UTF-8 byte order mark is skipped and CR LF read as LF.
    /// A NUL anywhere makes it invalid: git cuts a key's name there, so `[include "path` NUL
    /// `x"]` is `include.path` to git and a harmless name to this reader.
    static func parse(bytes input: [UInt8]) -> [Entry]? {
        guard !input.contains(0) else { return nil }
        var bytes = input
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        var lf: [UInt8] = []
        lf.reserveCapacity(bytes.count)
        for (i, b) in bytes.enumerated() where !(b == 0x0D && i + 1 < bytes.count && bytes[i + 1] == 0x0A) { lf.append(b) }
        var p = Parser(lf.map { Unicode.Scalar($0) })
        return p.parse()
    }

    /// The one `url` of `[remote "origin"]`; nil when there is none or more than one
    /// (git fetches from the first, so which repository the clone holds is not certain).
    static func originURL(_ entries: [Entry]) -> String? {
        let urls = entries.filter { $0.section == "remote" && $0.subsection == "origin" && $0.key == "url" }
        return urls.count == 1 ? urls[0].value : nil
    }

    /// Whether the configuration includes other files, which git follows and this reader
    /// does not: `[include]` without a subsection, `[includeIf "…"]` with its condition.
    /// Git follows neither `[include "x"]` nor `[includeIf]` (checked against git 2.55).
    static func hasInclude(_ entries: [Entry]) -> Bool {
        entries.contains { ($0.section == "include" && $0.subsection == nil)
            || ($0.section == "includeif" && $0.subsection != nil) }
    }

    /// Whether `extensions.worktreeConfig` appears at all, whatever its value: when it is
    /// on, git also reads `.git/config.worktree`; any entry of it keeps git from running.
    static func hasWorktreeConfig(_ entries: [Entry]) -> Bool {
        entries.contains { $0.section == "extensions" && $0.subsection == nil && $0.key == "worktreeconfig" }
    }

    /// Whether the clone is a partial clone: a remote marked `promisor` (not explicitly
    /// false) or given a `partialclonefilter`, or `extensions.partialClone` set. The remote
    /// keys count only under a remote's name, the extension only without a subsection.
    static func isPartialClone(_ entries: [Entry]) -> Bool {
        entries.contains { e in
            switch (e.section, e.subsection != nil, e.key) {
            case ("extensions", false, "partialclone"), ("remote", true, "partialclonefilter"): return true
            case ("remote", true, "promisor"):
                return !["false", "no", "off", "0"].contains((e.value ?? "true").lowercased())
            default: return false
            }
        }
    }

    private struct Parser {
        let c: [Unicode.Scalar]
        var i = 0
        var section: String?
        var subsection: String?
        var out: [Entry] = []

        init(_ c: [Unicode.Scalar]) { self.c = c }

        var atEnd: Bool { i >= c.count }

        /// After a key git skips only spaces and tabs.
        mutating func skipBlanks() { while !atEnd, c[i] == " " || c[i] == "\t" { i += 1 } }
        /// Where git uses its own `isspace` (start of a line, between a section name and its
        /// subsection, in a value), a carriage return not followed by a line feed is a blank
        /// too; a form feed or vertical tab is not (checked against git 2.55).
        func isSpace(_ s: Unicode.Scalar) -> Bool { s == " " || s == "\t" || s == "\r" }
        mutating func skipSpaces() { while !atEnd, isSpace(c[i]) { i += 1 } }
        mutating func skipLine() { while !atEnd, c[i] != "\n" { i += 1 } }

        mutating func parse() -> [Entry]? {
            while true {
                skipSpaces()
                if atEnd { return out }
                switch c[i] {
                case "\n": i += 1
                case "#", ";": skipLine()
                case "[": guard header() else { return nil }
                default: guard entry() else { return nil }
                }
            }
        }

        /// `[name]`, `[name "sub"]` or the old `[name.sub]`.
        mutating func header() -> Bool {
            i += 1
            var name = ""
            while !atEnd, isNameChar(c[i]) { name.unicodeScalars.append(c[i]); i += 1 }
            guard !name.isEmpty else { return false }
            // as git: after the name comes `]`, or blanks and then a quoted subsection
            let blankStart = i
            skipSpaces()
            let hadBlanks = i > blankStart
            var sub: String?
            if !atEnd, c[i] == "\"" {
                guard hadBlanks else { return false }   // `[remote"origin"]`
                i += 1
                var s = ""
                while !atEnd, c[i] != "\"" {
                    if c[i] == "\n" { return false }
                    if c[i] == "\\" { i += 1; guard !atEnd, c[i] != "\n" else { return false } }
                    s.unicodeScalars.append(c[i]); i += 1
                }
                guard !atEnd else { return false }
                i += 1
                // git requires `]` right after the closing quote: no blanks here. A dotted name splits
                // as git splits the key: `[remote.x "origin"]` is the remote `x.origin`, in section `remote`
                if let dot = name.firstIndex(of: ".") {
                    sub = String(name[name.index(after: dot)...]).lowercased() + "." + s
                    name = String(name[..<dot])
                } else {
                    sub = s
                }
            } else if hadBlanks {
                return false                             // `[core ]`: blanks must lead to a quote
            } else if let dot = name.firstIndex(of: ".") {
                sub = String(name[name.index(after: dot)...]).lowercased()
                name = String(name[..<dot])
            }
            guard !atEnd, c[i] == "]" else { return false }
            i += 1
            section = name.lowercased()
            subsection = sub
            // a header is recorded even when no key follows: an empty `[include]` counts
            out.append(Entry(section: name.lowercased(), subsection: sub, key: "", value: nil))
            return true
        }

        /// `key`, or `key = value`; a key outside any section is an error.
        mutating func entry() -> Bool {
            guard let section, isLetter(c[i]) else { return false }
            var key = ""
            while !atEnd, isLetter(c[i]) || isDigit(c[i]) || c[i] == "-" { key.unicodeScalars.append(c[i]); i += 1 }
            skipBlanks()
            // as git: after a key comes the end of the line or `=`; a comment here is invalid
            if atEnd || c[i] == "\n" {
                out.append(Entry(section: section, subsection: subsection, key: key.lowercased(), value: nil))
                return true
            }
            guard c[i] == "=" else { return false }
            i += 1
            skipBlanks()
            guard let value = value() else { return false }
            out.append(Entry(section: section, subsection: subsection, key: key.lowercased(), value: value))
            return true
        }

        /// A value up to the end of its line: quotes removed, escapes applied, trailing
        /// blanks outside quotes dropped, a comment outside quotes ignored.
        mutating func value() -> String? {
            var v = ""
            var pending = ""   // blanks outside quotes, kept only if more text follows
            var quoted = false
            while !atEnd {
                let ch = c[i]
                if ch == "\n" {
                    if quoted { return nil }
                    break
                }
                if !quoted, ch == "#" || ch == ";" { skipLine(); break }
                if ch == "\"" { v += pending; pending = ""; quoted.toggle(); i += 1; continue }
                if ch == "\\" {
                    guard i + 1 < c.count else { return nil }
                    let next = c[i + 1]
                    i += 2
                    if next == "\n" { continue }   // a continued line
                    let mapped: Unicode.Scalar
                    switch next {
                    case "n": mapped = "\n"
                    case "t": mapped = "\t"
                    case "b": mapped = "\u{8}"   // a backspace character, as git reads it
                    case "\\", "\"": mapped = next
                    default: return nil
                    }
                    v += pending; pending = ""
                    v.unicodeScalars.append(mapped)
                    continue
                }
                // blanks before any content are skipped (git does so, also after a continued line)
                if !quoted, isSpace(ch) {
                    if !v.isEmpty { pending.unicodeScalars.append(ch) }
                    i += 1; continue
                }
                v += pending; pending = ""
                v.unicodeScalars.append(ch)
                i += 1
            }
            return quoted ? nil : v
        }

        func isLetter(_ s: Unicode.Scalar) -> Bool { (s >= "a" && s <= "z") || (s >= "A" && s <= "Z") }
        func isDigit(_ s: Unicode.Scalar) -> Bool { s >= "0" && s <= "9" }
        func isNameChar(_ s: Unicode.Scalar) -> Bool { isLetter(s) || isDigit(s) || s == "-" || s == "." }
    }
}

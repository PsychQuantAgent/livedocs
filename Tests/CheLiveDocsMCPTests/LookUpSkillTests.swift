import XCTest

/// What the look-up skill's text says. A test cannot see how the model routes a question;
/// it can see that the rules the model reads are there, in the order the spec gives them.
final class LookUpSkillTests: XCTestCase {
    private func skill() throws -> String {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: packageRoot.appendingPathComponent("plugins/livedocs/skills/look-up/SKILL.md"), encoding: .utf8)
    }

    /// The offset of each phrase in `text`, which must hold it.
    private func offsets(_ phrases: [String], in text: String) throws -> [Int] {
        try phrases.map { phrase in
            let found = try XCTUnwrap(text.range(of: phrase), "the skill does not say: \(phrase)")
            return text.distance(from: text.startIndex, to: found.lowerBound)
        }
    }

    // spec-example: explicit-doc-lookup / Argument-shape classification
    func testArgumentShapesAreStatedInOrder() throws {
        let text = try skill()
        let shapes = try offsets(["1. **URL**", "2. **Ecosystem hint**", "3. **Language**", "4. **Package**"], in: text)
        XCTAssertEqual(shapes, shapes.sorted())

        // inside the URL rule: a GitHub repository first, then the docs site, then an API schema
        let start = text.index(text.startIndex, offsetBy: shapes[0]), end = text.index(text.startIndex, offsetBy: shapes[1])
        let rule = text[start..<end].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let routes = try offsets(["host `github.com`, path `/<owner>/<name>`",
                                  "named `graphql`",
                                  "`resolve_source{repo:\"<owner>/<name>\"}`",
                                  "lists the repository page → `fetch_docs` the URL you were given",
                                  "lists a local copy → find the file there",
                                  "lists nothing → say the repository can be read neither remotely nor locally",
                                  "has no `repo` parameter (server 0.9.0, the last one for macOS 13 and 14) → `fetch_docs` the URL you were given",
                                  "Any other URL: `resolve_source{docs_url}`",
                                  "Route to `introspect{kind:\"openapi\"|\"graphql\"}` instead only when",
                                  "`/graphql` → graphql; `/openapi.json`, `/openapi.yaml`, `/swagger.json`, `/swagger.yaml` → openapi",
                                  "`{\"sources\":[]}` (`/graphql` paths → graphql, everything else → openapi"], in: rule)
        XCTAssertEqual(routes, routes.sorted(), "the routes of the URL rule are not in the spec's order")
    }

    // spec-example: explicit-doc-lookup / finding a page of a repository in a local copy
    func testFindingAPageInALocalCopyIsStated() throws {
        let text = try skill().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let rules = try offsets(["lists a local copy → find the file there",
                                 "without its query and fragment, percent-decoded",
                                 "after `/blob/`, `/tree/`, `/raw/` or `/blame/`",
                                 "Take one part as the name, take `local.repository_folder` off the front of the path",
                                 "When the path is not under that folder, or the copy has no such file or folder, take one part more as the name",
                                 "then say which name and path you assumed",
                                 "none found → say that the copy does not hold the page",
                                 "`repository_folder` is `null` → say so and ask which file of the copy is meant",
                                 "A URL that names no path (the repository itself, or `/tree/` and one part) → the copy's `README.md`",
                                 "Any other page (an issue, a wiki page) → say that a local copy does not hold it",
                                 "Name the file you read"], in: text)
        XCTAssertEqual(rules, rules.sorted(), "the rules are not in the spec's order")
    }

    // spec-example: local-copy-source / local copy rules in the skill
    func testLocalCopyRulesAreStatedInOrder() throws {
        let text = try skill().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let rules = try offsets(["**private repository docs**",
                                 "`resolve_source{repo:\"owner/name\"}`",
                                 "the response lists `localCopy` sources",
                                 "a `localCopy` source makes no `latest_version` call",
                                 "`true` → ask the user whether to update the copy, and update it only after they confirm",
                                 "always ask, also when the difference seems not to matter",
                                 "when `check` refuses, do not ask: say why",
                                 "declined, or `false` → answer from the copy as it is",
                                 "`null` → answer from the copy and say the remote state is unknown",
                                 "update-clone.sh\" check '<local.copy>' <local.version> <local.remote_version>",
                                 "Any other status: the check could not be made; say so, and do not ask.",
                                 "2. Ask, naming the folder and the two commits. After they confirm:",
                                 "update-clone.sh\" update '<local.copy>' <local.version> <local.remote_version> <token>",
                                 "If it was stopped, or ended with any other status, say what you say after 4, and do not run it again",
                                 "call `resolve_source{repo}` again"], in: text)
        XCTAssertEqual(rules, rules.sorted(), "the rules are not in the spec's order")
    }
}

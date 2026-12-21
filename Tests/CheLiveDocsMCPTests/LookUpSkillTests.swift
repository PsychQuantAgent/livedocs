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
                                  "lists a local copy → `fetch_docs` the path the URL names",
                                  "lists nothing → say the repository can be read neither remotely nor locally",
                                  "Any other URL: `resolve_source{docs_url}`",
                                  "Route to `introspect{kind:\"openapi\"|\"graphql\"}` instead only when"], in: rule)
        XCTAssertEqual(routes, routes.sorted(), "the routes of the URL rule are not in the spec's order")
    }
}

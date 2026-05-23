import XCTest
@testable import GitHubDiffViewer

final class DiffParserTests: XCTestCase {
    func testParsesUnifiedDiffLineNumbersAndKinds() {
        let file = PullRequestFile(
            sha: "abc",
            filename: "Sources/App.swift",
            status: "modified",
            additions: 2,
            deletions: 1,
            changes: 4,
            patch: """
            @@ -10,3 +10,4 @@ struct App {
             let existing = true
            -let removed = false
            +let added = true
            +let second = 2
            """,
            previousFilename: nil
        )

        let diff = DiffParser.parse(file: file)

        XCTAssertEqual(diff.lines.count, 5)
        XCTAssertEqual(diff.lines[0].kind, .hunk)
        XCTAssertEqual(diff.lines[1].oldLine, 10)
        XCTAssertEqual(diff.lines[1].newLine, 10)
        XCTAssertEqual(diff.lines[2].kind, .deletion)
        XCTAssertEqual(diff.lines[2].oldLine, 11)
        XCTAssertNil(diff.lines[2].newLine)
        XCTAssertEqual(diff.lines[3].kind, .addition)
        XCTAssertNil(diff.lines[3].oldLine)
        XCTAssertEqual(diff.lines[3].newLine, 11)
        XCTAssertEqual(diff.lines[4].newLine, 12)
    }

    func testBuildsNestedFileTreeWithFoldersBeforeFiles() {
        let files = [
            makeDiffFile(path: "README.md"),
            makeDiffFile(path: "Sources/App/View.swift"),
            makeDiffFile(path: "Sources/App/Store.swift")
        ]

        let nodes = FileTreeBuilder.build(from: files)

        XCTAssertEqual(nodes.map(\.name), ["Sources", "README.md"])
        XCTAssertEqual(nodes[0].children?.first?.name, "App")
        XCTAssertEqual(nodes[0].children?.first?.children?.map(\.name), ["Store.swift", "View.swift"])
    }

    func testDetectsSQLFilesForSyntaxHighlighting() {
        XCTAssertEqual(SyntaxLanguage(path: "db/schema.sql"), .sql)
        XCTAssertEqual(SyntaxLanguage(path: "migrations/001_create_users.ddl"), .sql)
        XCTAssertEqual(SyntaxLanguage(path: "queries/update_user.dml"), .sql)
    }

    func testLargeDiffKeepsOneModelPerLineForLazyRendering() {
        let generatedLines = (1...5_000)
            .map { "+let value\($0) = \($0)" }
            .joined(separator: "\n")

        let file = PullRequestFile(
            sha: nil,
            filename: "Generated.swift",
            status: "added",
            additions: 5_000,
            deletions: 0,
            changes: 5_000,
            patch: "@@ -0,0 +1,5000 @@\n\(generatedLines)",
            previousFilename: nil
        )

        let diff = DiffParser.parse(file: file)

        XCTAssertEqual(diff.lines.count, 5_001)
        XCTAssertEqual(diff.lines.last?.newLine, 5_000)
        XCTAssertEqual(diff.lines.last?.kind, .addition)
    }

    private func makeDiffFile(path: String) -> DiffFile {
        DiffFile(path: path, previousPath: nil, status: "modified", additions: 1, deletions: 0, changes: 1, lines: [])
    }
}

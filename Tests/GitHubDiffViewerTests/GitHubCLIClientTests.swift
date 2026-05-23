import XCTest
@testable import GitHubDiffViewer

final class GitHubCLIClientTests: XCTestCase {
    func testBuildsPullRequestListArguments() {
        let repository = RepositoryRef(owner: "owner", name: "repo")

        XCTAssertEqual(
            GitHubCLIClient.pullRequestArguments(repository: repository),
            [
                "pr", "list",
                "--repo", "owner/repo",
                "--state", "open",
                "--limit", "50",
                "--json", "number,title,state,isDraft,author,headRefName,baseRefName,url,updatedAt,mergeStateStatus"
            ]
        )
    }

    func testBuildsPullRequestFileArguments() {
        let repository = RepositoryRef(owner: "owner", name: "repo")

        XCTAssertEqual(
            GitHubCLIClient.pullRequestFileArguments(repository: repository, number: 42, page: 3),
            [
                "api",
                "-X", "GET",
                "repos/owner/repo/pulls/42/files",
                "-F", "per_page=100",
                "-F", "page=3"
            ]
        )
    }

    func testBuildsPullRequestReviewCommentArguments() {
        let repository = RepositoryRef(owner: "owner", name: "repo")

        XCTAssertEqual(
            GitHubCLIClient.pullRequestReviewCommentArguments(repository: repository, number: 42, page: 3),
            [
                "api",
                "-X", "GET",
                "repos/owner/repo/pulls/42/comments",
                "-F", "per_page=100",
                "-F", "page=3"
            ]
        )
    }

    func testBuildsAuthenticatedUserArguments() {
        XCTAssertEqual(GitHubCLIClient.authenticatedUserArguments(), ["api", "-X", "GET", "user"])
    }

    func testFetchPullRequestsUsesGitHubCLIJSON() async throws {
        let runner = StubGitHubCLIRunner(responses: [
            .success(
                """
                [
                  {
                    "id": 1001,
                    "number": 17,
                    "title": "Add CLI fetching",
                    "state": "OPEN",
                    "isDraft": false,
                    "author": { "login": "octocat" },
                    "headRefName": "feature/cli",
                    "baseRefName": "main",
                    "url": "https://github.com/owner/repo/pull/17",
                    "updatedAt": "2026-05-20T10:15:30Z",
                    "mergeStateStatus": "CLEAN"
                  }
                ]
                """.data(using: .utf8)!
            )
        ])
        let client = GitHubCLIClient(runner: runner)
        let repository = RepositoryRef(owner: "owner", name: "repo")

        let pullRequests = try await client.fetchPullRequests(repository: repository)

        XCTAssertEqual(pullRequests.count, 1)
        XCTAssertEqual(pullRequests.first?.number, 17)
        XCTAssertEqual(pullRequests.first?.head.ref, "feature/cli")
        XCTAssertEqual(pullRequests.first?.mergeStateStatus, "CLEAN")
        let calls = await runner.recordedCalls()
        XCTAssertEqual(calls, [GitHubCLIClient.pullRequestArguments(repository: repository)])
    }

    func testFetchPullRequestFilesPaginatesUntilPartialPage() async throws {
        let runner = StubGitHubCLIRunner(responses: [
            .success(filePageJSON(count: 100, offset: 0)),
            .success(filePageJSON(count: 1, offset: 100))
        ])
        let client = GitHubCLIClient(runner: runner)
        let repository = RepositoryRef(owner: "owner", name: "repo")

        let files = try await client.fetchPullRequestFiles(repository: repository, number: 42)

        XCTAssertEqual(files.count, 101)
        XCTAssertEqual(files.last?.filename, "Sources/File100.swift")
        let calls = await runner.recordedCalls()
        XCTAssertEqual(
            calls,
            [
                GitHubCLIClient.pullRequestFileArguments(repository: repository, number: 42, page: 1),
                GitHubCLIClient.pullRequestFileArguments(repository: repository, number: 42, page: 2)
            ]
        )
    }

    func testFetchPullRequestReviewCommentsPaginatesUntilPartialPage() async throws {
        let runner = StubGitHubCLIRunner(responses: [
            .success(reviewCommentPageJSON(count: 100, offset: 0)),
            .success(reviewCommentPageJSON(count: 1, offset: 100))
        ])
        let client = GitHubCLIClient(runner: runner)
        let repository = RepositoryRef(owner: "owner", name: "repo")

        let comments = try await client.fetchPullRequestReviewComments(repository: repository, number: 42)

        XCTAssertEqual(comments.count, 101)
        XCTAssertEqual(comments.last?.body, "Comment 100")
        XCTAssertEqual(comments.last?.targetLine, 101)
        let calls = await runner.recordedCalls()
        XCTAssertEqual(
            calls,
            [
                GitHubCLIClient.pullRequestReviewCommentArguments(repository: repository, number: 42, page: 1),
                GitHubCLIClient.pullRequestReviewCommentArguments(repository: repository, number: 42, page: 2)
            ]
        )
    }

    func testInvalidJSONBecomesReadableClientError() async {
        let runner = StubGitHubCLIRunner(responses: [
            .success(Data("not json".utf8))
        ])
        let client = GitHubCLIClient(runner: runner)

        do {
            _ = try await client.fetchPullRequests(repository: RepositoryRef(owner: "owner", name: "repo"))
            XCTFail("Expected invalid response error")
        } catch let error as GitHubClientError {
            XCTAssertEqual(error.localizedDescription, "GitHub CLI returned a response the app could not read.")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private func filePageJSON(count: Int, offset: Int) -> Data {
        let files = (offset..<(offset + count)).map { index in
            """
            {
              "sha": null,
              "filename": "Sources/File\(index).swift",
              "status": "modified",
              "additions": 1,
              "deletions": 0,
              "changes": 1,
              "patch": "@@ -1,1 +1,1 @@\\n-let old = true\\n+let new = true",
              "previous_filename": null
            }
            """
        }
        return Data("[\(files.joined(separator: ","))]".utf8)
    }

    private func reviewCommentPageJSON(count: Int, offset: Int) -> Data {
        let comments = (offset..<(offset + count)).map { index in
            """
            {
              "id": \(index),
              "path": "Sources/File.swift",
              "body": "Comment \(index)",
              "user": { "login": "reviewer" },
              "line": \(index + 1),
              "original_line": null,
              "side": "RIGHT",
              "diff_hunk": "@@ -1,1 +1,1 @@",
              "html_url": "https://github.com/owner/repo/pull/42#discussion_r\(index)"
            }
            """
        }
        return Data("[\(comments.joined(separator: ","))]".utf8)
    }
}

private actor StubGitHubCLIRunner: GitHubCLIRunning {
    private var responses: [Result<Data, Error>]
    private var calls: [[String]] = []

    init(responses: [Result<Data, Error>]) {
        self.responses = responses
    }

    func run(arguments: [String]) async throws -> Data {
        calls.append(arguments)
        guard !responses.isEmpty else {
            throw GitHubClientError.commandFailed(statusCode: 1, message: "No stub response")
        }
        return try responses.removeFirst().get()
    }

    func recordedCalls() -> [[String]] {
        calls
    }
}

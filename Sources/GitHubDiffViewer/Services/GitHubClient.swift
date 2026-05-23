import Foundation

enum GitHubClientError: LocalizedError {
    case invalidRepository
    case invalidResponse
    case ghNotInstalled
    case ghNotAuthenticated
    case commandFailed(statusCode: Int32, message: String)

    var errorDescription: String? {
        switch self {
        case .invalidRepository:
            "Enter a repository as owner/name or a GitHub repository URL."
        case .invalidResponse:
            "GitHub CLI returned a response the app could not read."
        case .ghNotInstalled:
            "GitHub CLI is not installed or could not be found. Install it with Homebrew (`brew install gh`) or from cli.github.com."
        case .ghNotAuthenticated:
            "GitHub CLI is not authenticated. Run `gh auth login` in Terminal, then refresh."
        case .commandFailed(_, let message):
            "GitHub CLI error: \(message)"
        }
    }
}

protocol GitHubFetching: Sendable {
    func fetchAuthenticatedUser() async throws -> AuthenticatedGitHubUser
    func fetchPullRequests(repository: RepositoryRef) async throws -> [GitHubPullRequest]
    func fetchPullRequestFiles(repository: RepositoryRef, number: Int) async throws -> [PullRequestFile]
    func fetchPullRequestReviewComments(repository: RepositoryRef, number: Int) async throws -> [PullRequestReviewComment]
}

protocol GitHubCLIRunning: Sendable {
    func run(arguments: [String]) async throws -> Data
}

actor GitHubCLIClient: GitHubFetching {
    private let decoder: JSONDecoder
    private let runner: any GitHubCLIRunning

    init(runner: any GitHubCLIRunning = GitHubCLIProcessRunner()) {
        self.runner = runner
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func fetchAuthenticatedUser() async throws -> AuthenticatedGitHubUser {
        let data = try await runner.run(arguments: Self.authenticatedUserArguments())
        return try decode(AuthenticatedGitHubUser.self, from: data)
    }

    func fetchPullRequests(repository: RepositoryRef) async throws -> [GitHubPullRequest] {
        let data = try await runner.run(arguments: Self.pullRequestArguments(repository: repository))
        return try decode([GitHubPullRequest].self, from: data)
    }

    func fetchPullRequestFiles(repository: RepositoryRef, number: Int) async throws -> [PullRequestFile] {
        var files: [PullRequestFile] = []

        for page in 1...30 {
            let data = try await runner.run(arguments: Self.pullRequestFileArguments(repository: repository, number: number, page: page))
            let pageFiles = try decode([PullRequestFile].self, from: data)
            files.append(contentsOf: pageFiles)

            if pageFiles.count < 100 {
                break
            }
        }

        return files
    }

    func fetchPullRequestReviewComments(repository: RepositoryRef, number: Int) async throws -> [PullRequestReviewComment] {
        var comments: [PullRequestReviewComment] = []

        for page in 1...30 {
            let data = try await runner.run(arguments: Self.pullRequestReviewCommentArguments(repository: repository, number: number, page: page))
            let pageComments = try decode([PullRequestReviewComment].self, from: data)
            comments.append(contentsOf: pageComments)

            if pageComments.count < 100 {
                break
            }
        }

        return comments
    }

    static func pullRequestArguments(repository: RepositoryRef) -> [String] {
        [
            "pr", "list",
            "--repo", repository.displayName,
            "--state", "open",
            "--limit", "50",
            "--json", "number,title,state,isDraft,author,headRefName,baseRefName,url,updatedAt,mergeStateStatus"
        ]
    }

    static func authenticatedUserArguments() -> [String] {
        ["api", "-X", "GET", "user"]
    }

    static func pullRequestFileArguments(repository: RepositoryRef, number: Int, page: Int) -> [String] {
        [
            "api",
            "-X", "GET",
            "repos/\(repository.owner)/\(repository.name)/pulls/\(number)/files",
            "-F", "per_page=100",
            "-F", "page=\(page)"
        ]
    }

    static func pullRequestReviewCommentArguments(repository: RepositoryRef, number: Int, page: Int) -> [String] {
        [
            "api",
            "-X", "GET",
            "repos/\(repository.owner)/\(repository.name)/pulls/\(number)/comments",
            "-F", "per_page=100",
            "-F", "page=\(page)"
        ]
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw GitHubClientError.invalidResponse
        }
    }
}

struct GitHubCLIProcessRunner: GitHubCLIRunning {
    func run(arguments: [String]) async throws -> Data {
        try await Task.detached {
            try Self.runSynchronously(arguments: arguments)
        }.value
    }

    private static func runSynchronously(arguments: [String]) throws -> Data {
        let process = Process()
        let invocation = executableInvocation()
        process.executableURL = invocation.executableURL
        process.arguments = invocation.argumentsPrefix + arguments
        process.environment = processEnvironment()

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
        } catch {
            throw GitHubClientError.ghNotInstalled
        }

        let timeout = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 30, execute: timeout)

        let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
        let errorOutput = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()

        guard process.terminationStatus == 0 else {
            throw error(for: process.terminationStatus, output: output, errorOutput: errorOutput)
        }

        return output
    }

    private static func executableInvocation() -> (executableURL: URL, argumentsPrefix: [String]) {
        for path in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"] where FileManager.default.isExecutableFile(atPath: path) {
            return (URL(fileURLWithPath: path), [])
        }

        return (URL(fileURLWithPath: "/usr/bin/env"), ["gh"])
    }

    private static func processEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let defaultPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let path = environment["PATH"], !path.isEmpty {
            environment["PATH"] = "\(defaultPath):\(path)"
        } else {
            environment["PATH"] = defaultPath
        }
        return environment
    }

    private static func error(for statusCode: Int32, output: Data, errorOutput: Data) -> GitHubClientError {
        let message = commandMessage(output: output, errorOutput: errorOutput)

        if statusCode == 127 || message.localizedCaseInsensitiveContains("no such file") {
            return .ghNotInstalled
        }

        if message.localizedCaseInsensitiveContains("gh auth login")
            || message.localizedCaseInsensitiveContains("not logged into")
            || message.localizedCaseInsensitiveContains("authentication required") {
            return .ghNotAuthenticated
        }

        return .commandFailed(statusCode: statusCode, message: message)
    }

    private static func commandMessage(output: Data, errorOutput: Data) -> String {
        let data = errorOutput.isEmpty ? output : errorOutput
        let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "Command failed without an error message." : message
    }
}

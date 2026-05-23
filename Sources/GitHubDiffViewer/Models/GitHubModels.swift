import Foundation

struct RepositoryRef: Hashable, Sendable {
    let owner: String
    let name: String

    var displayName: String {
        "\(owner)/\(name)"
    }

    static func parse(_ text: String) throws -> RepositoryRef {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if let url = URL(string: trimmed), let host = url.host(), host.localizedCaseInsensitiveContains("github.com") {
            let parts = url.pathComponents.filter { $0 != "/" }
            if parts.count >= 2 {
                return RepositoryRef(owner: parts[0], name: parts[1].replacingOccurrences(of: ".git", with: ""))
            }
        }

        let pieces = trimmed.split(separator: "/", omittingEmptySubsequences: true)
        guard pieces.count == 2 else {
            throw GitHubClientError.invalidRepository
        }

        return RepositoryRef(owner: String(pieces[0]), name: String(pieces[1]).replacingOccurrences(of: ".git", with: ""))
    }
}

struct GitHubUser: Decodable, Hashable, Sendable {
    let login: String
    let avatarURL: URL?

    enum CodingKeys: String, CodingKey {
        case login
        case avatarURL = "avatar_url"
    }
}

struct AuthenticatedGitHubUser: Decodable, Hashable, Sendable {
    let login: String
    let name: String?
    let avatarURL: URL?

    enum CodingKeys: String, CodingKey {
        case login
        case name
        case avatarURL = "avatar_url"
    }

    var displayName: String {
        name?.isEmpty == false ? name! : login
    }

    var initials: String {
        let source = displayName
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
        let value = String(source).uppercased()
        return value.isEmpty ? String(login.prefix(2)).uppercased() : value
    }
}

struct GitHubBranchRef: Decodable, Hashable, Sendable {
    let ref: String
    let sha: String
}

struct GitHubPullRequest: Decodable, Identifiable, Hashable, Sendable {
    let id: Int
    let number: Int
    let title: String
    let state: String
    let draft: Bool
    let mergeStateStatus: String?
    let user: GitHubUser
    let head: GitHubBranchRef
    let base: GitHubBranchRef
    let htmlURL: URL
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case number
        case title
        case state
        case draft
        case isDraft
        case mergeStateStatus
        case user
        case author
        case head
        case headRefName
        case base
        case baseRefName
        case htmlURL = "html_url"
        case url
        case updatedAt = "updated_at"
        case updatedAtCLI = "updatedAt"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        number = try container.decode(Int.self, forKey: .number)
        id = (try? container.decode(Int.self, forKey: .id)) ?? number
        title = try container.decode(String.self, forKey: .title)
        state = ((try? container.decode(String.self, forKey: .state)) ?? "open").lowercased()
        draft = (try? container.decode(Bool.self, forKey: .draft))
            ?? (try? container.decode(Bool.self, forKey: .isDraft))
            ?? false
        mergeStateStatus = try? container.decode(String.self, forKey: .mergeStateStatus)
        if let user = try? container.decode(GitHubUser.self, forKey: .user) {
            self.user = user
        } else {
            self.user = try container.decode(GitHubUser.self, forKey: .author)
        }

        if let head = try? container.decode(GitHubBranchRef.self, forKey: .head) {
            self.head = head
        } else {
            self.head = GitHubBranchRef(ref: try container.decode(String.self, forKey: .headRefName), sha: "")
        }

        if let base = try? container.decode(GitHubBranchRef.self, forKey: .base) {
            self.base = base
        } else {
            self.base = GitHubBranchRef(ref: try container.decode(String.self, forKey: .baseRefName), sha: "")
        }

        if let htmlURL = try? container.decode(URL.self, forKey: .htmlURL) {
            self.htmlURL = htmlURL
        } else {
            self.htmlURL = try container.decode(URL.self, forKey: .url)
        }

        if let updatedAt = try? container.decode(Date.self, forKey: .updatedAt) {
            self.updatedAt = updatedAt
        } else {
            self.updatedAt = try container.decode(Date.self, forKey: .updatedAtCLI)
        }
    }
}

struct PullRequestFile: Decodable, Identifiable, Hashable, Sendable {
    var id: String { filename }

    let sha: String?
    let filename: String
    let status: String
    let additions: Int
    let deletions: Int
    let changes: Int
    let patch: String?
    let previousFilename: String?

    enum CodingKeys: String, CodingKey {
        case sha
        case filename
        case status
        case additions
        case deletions
        case changes
        case patch
        case previousFilename = "previous_filename"
    }
}

struct PullRequestReviewComment: Decodable, Identifiable, Hashable, Sendable {
    let id: Int
    let path: String
    let body: String
    let user: GitHubUser
    let line: Int?
    let originalLine: Int?
    let side: String?
    let diffHunk: String?
    let htmlURL: URL?

    enum CodingKeys: String, CodingKey {
        case id
        case path
        case body
        case user
        case line
        case originalLine = "original_line"
        case side
        case diffHunk = "diff_hunk"
        case htmlURL = "html_url"
    }

    var targetLine: Int? {
        line ?? originalLine
    }
}

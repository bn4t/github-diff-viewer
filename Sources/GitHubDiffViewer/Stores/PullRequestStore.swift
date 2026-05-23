import Foundation
import Observation

enum DiffViewMode: String, CaseIterable, Identifiable {
    case split = "Split"
    case unified = "Unified"

    var id: String { rawValue }
}

@MainActor
@Observable
final class PullRequestStore {
    var repositoryText: String {
        didSet { UserDefaults.standard.set(repositoryText, forKey: Self.repositoryKey) }
    }

    var pullRequests: [GitHubPullRequest] = []
    var selectedPullRequestID: GitHubPullRequest.ID?
    var diffFiles: [DiffFile] = []
    var reviewComments: [PullRequestReviewComment] = []
    var selectedFileID: DiffFile.ID?
    var pullRequestPhase: LoadingPhase = .idle
    var diffPhase: LoadingPhase = .idle
    var pullRequestSearchText = ""
    var fileSearchText = ""
    var isFileSidebarVisible = true
    var diffViewMode: DiffViewMode = .split
    var viewedFileIDs: Set<DiffFile.ID> = []
    var authenticatedUser: AuthenticatedGitHubUser?
    var authenticatedUserPhase: LoadingPhase = .idle
    var editorFontSize = 13
    var virtualizeLargeFiles = true
    var collapseUnchangedRegions = true
    var syncSplitHorizontalScroll = true

    private let client: any GitHubFetching
    private var diffCache: [GitHubPullRequest.ID: [DiffFile]] = [:]
    private var reviewCommentCache: [GitHubPullRequest.ID: [PullRequestReviewComment]] = [:]
    private static let repositoryKey = "repositoryText"

    init(client: any GitHubFetching) {
        self.client = client
        repositoryText = UserDefaults.standard.string(forKey: Self.repositoryKey) ?? "swiftlang/swift"
    }

    var canRefresh: Bool {
        (try? RepositoryRef.parse(repositoryText)) != nil && !pullRequestPhase.isLoading && !diffPhase.isLoading
    }

    var filteredPullRequests: [GitHubPullRequest] {
        let trimmed = pullRequestSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return pullRequests }

        return pullRequests.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || "\($0.number)".contains(trimmed)
                || $0.user.login.localizedCaseInsensitiveContains(trimmed)
                || $0.head.ref.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var selectedPullRequest: GitHubPullRequest? {
        guard let selectedPullRequestID else { return nil }
        return pullRequests.first { $0.id == selectedPullRequestID }
    }

    var selectedFile: DiffFile? {
        guard let selectedFileID else { return diffFiles.first }
        return diffFiles.first { $0.id == selectedFileID }
    }

    var filteredDiffFiles: [DiffFile] {
        let query = fileSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return diffFiles }

        return diffFiles.filter {
            $0.path.fuzzyMatches(query) || $0.displayName.fuzzyMatches(query)
        }
    }

    var diffSummary: (files: Int, additions: Int, deletions: Int, lines: Int) {
        (
            diffFiles.count,
            diffFiles.reduce(0) { $0 + $1.additions },
            diffFiles.reduce(0) { $0 + $1.deletions },
            diffFiles.reduce(0) { $0 + $1.lines.count }
        )
    }

    func refreshPullRequests() async {
        guard canRefresh else { return }

        do {
            let repository = try RepositoryRef.parse(repositoryText)
            let previousSelectedID = selectedPullRequestID
            let previousSelectedNumber = selectedPullRequest?.number
            pullRequestPhase = .loading("Fetching pull requests")

            let fetched = try await client.fetchPullRequests(repository: repository)
            pullRequests = fetched
            selectedPullRequestID = fetched.first { $0.id == previousSelectedID }?.id
                ?? fetched.first { $0.number == previousSelectedNumber }?.id
                ?? fetched.first?.id
            pullRequestPhase = .idle

            if let selectedPullRequestID {
                if selectedPullRequestID != previousSelectedID {
                    diffFiles = []
                    reviewComments = []
                    selectedFileID = nil
                    viewedFileIDs = []
                    await loadSelectedPullRequestFiles()
                } else if diffFiles.isEmpty {
                    await loadSelectedPullRequestFiles()
                }
            } else {
                diffFiles = []
                reviewComments = []
                selectedFileID = nil
                viewedFileIDs = []
            }
        } catch {
            pullRequestPhase = .failed(error.localizedDescription)
        }
    }

    func selectPullRequest(id: GitHubPullRequest.ID?) {
        guard selectedPullRequestID != id else { return }
        selectedPullRequestID = id
        diffFiles = id.flatMap { diffCache[$0] } ?? []
        reviewComments = id.flatMap { reviewCommentCache[$0] } ?? []
        selectedFileID = nil
        viewedFileIDs = []

        guard id != nil, diffFiles.isEmpty else {
            selectedFileID = diffFiles.first?.id
            return
        }
        Task { await loadSelectedPullRequestFiles() }
    }

    func selectFile(id: DiffFile.ID?) {
        selectedFileID = id
    }

    func toggleSelectedFileViewed() {
        guard let id = selectedFile?.id else { return }
        toggleFileViewed(id: id)
    }

    func toggleFileViewed(id: DiffFile.ID) {
        if viewedFileIDs.contains(id) {
            viewedFileIDs.remove(id)
        } else {
            viewedFileIDs.insert(id)
            if selectedFileID == id {
                selectNextFile(after: id)
            }
        }
    }

    func advanceToNextFile() {
        guard let id = selectedFile?.id else { return }
        selectNextFile(after: id)
    }

    private func selectNextFile(after id: DiffFile.ID) {
        guard let currentIndex = diffFiles.firstIndex(where: { $0.id == id }) else { return }
        let nextIndex = diffFiles.index(after: currentIndex)
        guard nextIndex < diffFiles.endIndex else { return }
        selectedFileID = diffFiles[nextIndex].id
    }

    func refreshAuthenticatedUser() async {
        do {
            authenticatedUserPhase = .loading("Checking GitHub account")
            authenticatedUser = try await client.fetchAuthenticatedUser()
            authenticatedUserPhase = .idle
        } catch {
            authenticatedUser = nil
            authenticatedUserPhase = .failed(error.localizedDescription)
        }
    }

    func loadSelectedPullRequestFiles() async {
        guard let selectedPullRequest else { return }

        do {
            let repository = try RepositoryRef.parse(repositoryText)
            diffPhase = .loading("Fetching diff")

            async let fetchedFiles = client.fetchPullRequestFiles(repository: repository, number: selectedPullRequest.number)
            async let fetchedComments = client.fetchPullRequestReviewComments(repository: repository, number: selectedPullRequest.number)
            let files = try await fetchedFiles
            let comments = (try? await fetchedComments) ?? []
            let previousSelectedFileID = selectedFileID
            diffFiles = DiffParser.parse(files: files)
            reviewComments = comments
            diffCache[selectedPullRequest.id] = diffFiles
            reviewCommentCache[selectedPullRequest.id] = comments
            selectedFileID = diffFiles.contains { $0.id == previousSelectedFileID } ? previousSelectedFileID : diffFiles.first?.id
            viewedFileIDs = viewedFileIDs.intersection(Set(diffFiles.map(\.id)))
            diffPhase = .idle
        } catch {
            diffPhase = .failed(error.localizedDescription)
        }
    }
}

private extension String {
    func fuzzyMatches(_ query: String) -> Bool {
        let haystack = lowercased()
        let needle = query.lowercased()
        guard !needle.isEmpty else { return true }

        var searchIndex = haystack.startIndex
        for character in needle {
            guard let match = haystack[searchIndex...].firstIndex(of: character) else {
                return false
            }
            searchIndex = haystack.index(after: match)
        }
        return true
    }
}

import SwiftUI

struct PullRequestSidebarView: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        VStack(spacing: 0) {
            RepositoryHeaderView(store: store)
                .padding([.horizontal, .top], 12)
                .padding(.bottom, 8)

            Divider()

            List(selection: pullRequestSelection) {
                Section("Pull Requests") {
                    ForEach(store.filteredPullRequests) { pullRequest in
                        PullRequestRow(pullRequest: pullRequest)
                            .tag(pullRequest.id)
                    }
                }
            }
            .listStyle(.sidebar)
            .overlay {
                if case .loading(let message) = store.pullRequestPhase {
                    LoadingOverlay(message: message)
                } else if store.filteredPullRequests.isEmpty {
                    ContentUnavailableView("No Pull Requests", systemImage: "arrow.triangle.pull", description: Text("Refresh a repository to load its open pull requests."))
                }
            }
        }
    }

    private var pullRequestSelection: Binding<GitHubPullRequest.ID?> {
        Binding {
            store.selectedPullRequestID
        } set: { newValue in
            store.selectPullRequest(id: newValue)
        }
    }
}

private struct RepositoryHeaderView: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("owner/repository", text: $store.repositoryText)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    Task { await store.refreshPullRequests() }
                }

            HStack {
                Label("GitHub", systemImage: "globe")
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    Task { await store.refreshPullRequests() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(!store.canRefresh)
                .help("Refresh pull requests")
            }
            .font(.caption)

            if case .failed(let message) = store.pullRequestPhase {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(3)
            }
        }
    }
}

private struct PullRequestRow: View {
    let pullRequest: GitHubPullRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("#\(pullRequest.number)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if pullRequest.draft {
                    Text("Draft")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Text(pullRequest.title)
                .lineLimit(2)

            Text("\(pullRequest.user.login)  \(pullRequest.head.ref) -> \(pullRequest.base.ref)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

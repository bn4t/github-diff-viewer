import SwiftUI

struct ContentView: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        ZStack {
            AppDesign.windowBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                AppToolbar(store: store)

                if let pullRequest = store.selectedPullRequest {
                    PullRequestContextStrip(store: store, pullRequest: pullRequest, summary: store.diffSummary)
                    DiffWorkspaceView(store: store)
                } else if case .loading(let message) = store.pullRequestPhase {
                    LoadingWorkspace(message: message)
                } else {
                    OnboardingWorkspace(store: store)
                }
            }
        }
        .foregroundStyle(AppDesign.textPrimary)
        .task {
            if store.authenticatedUser == nil {
                await store.refreshAuthenticatedUser()
            }

            if store.pullRequests.isEmpty {
                await store.refreshPullRequests()
            }
        }
    }
}

private struct AppToolbar: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        HStack(spacing: 12) {
            Button {
                store.isFileSidebarVisible.toggle()
            } label: {
                Image(systemName: store.isFileSidebarVisible ? "sidebar.leading" : "sidebar.right")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 30, height: 30)
                    .fullHitArea()
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppDesign.textSecondary)
            .help(store.isFileSidebarVisible ? "Hide file sidebar" : "Show file sidebar")

            Rectangle()
                .fill(AppDesign.hairline)
                .frame(width: 1, height: 24)

            PullRequestSwitcher(store: store)

            Spacer(minLength: 0)

            ViewModeControl(selection: $store.diffViewMode)

            Button {
                Task { await store.refreshPullRequests() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 30, height: 30)
                    .fullHitArea()
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppDesign.textSecondary)
            .disabled(!store.canRefresh)
            .help("Refresh pull requests")

            if let pullRequest = store.selectedPullRequest {
                Link(destination: pullRequest.htmlURL) {
                    Label("Open on GitHub", systemImage: "arrow.up.forward.square")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .frame(width: 148)
                        .fullHitArea()
                }
                .buttonStyle(.plain)
                .designGlass(cornerRadius: 8, interactive: true)
            } else {
                Color.clear
                    .frame(width: 148, height: 30)
            }

            SettingsLink {
                AvatarView(initials: store.authenticatedUser?.initials ?? "GH")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(AppDesign.glassFill)
        .overlay(alignment: .bottom) { HairlineDivider() }
        .liquidGlassPanel(cornerRadius: 0)
    }
}

private struct PullRequestSwitcher: View {
    @Bindable var store: PullRequestStore
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 9) {
                Circle()
                    .fill(AppDesign.statusOpen)
                    .frame(width: 8, height: 8)

                if let pullRequest = store.selectedPullRequest {
                    Text("#\(pullRequest.number)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppDesign.textSecondary)

                    Text(pullRequest.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(AppDesign.textPrimary)

                    PullRequestStatusBadge(pullRequest: pullRequest, compact: true)
                } else {
                    Text(store.repositoryText.isEmpty ? "Open a repository" : store.repositoryText)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                }

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AppDesign.textTertiary)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .frame(width: 380, alignment: .leading)
            .fullHitArea()
        }
        .buttonStyle(.plain)
        .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(store.selectedPullRequest == nil ? AppDesign.glassStroke : AppDesign.accent, lineWidth: 1)
        }
        .liquidGlassPanel(cornerRadius: 8, interactive: true)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            PullRequestSwitcherPopover(store: store) {
                isPresented = false
            }
        }
    }
}

private struct PullRequestSwitcherPopover: View {
    @Bindable var store: PullRequestStore
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                TextField("owner/repository", text: $store.repositoryText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit {
                        Task { await store.refreshPullRequests() }
                    }

                Button {
                    Task { await store.refreshPullRequests() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .fullHitArea()
                }
                .buttonStyle(.plain)
                .disabled(!store.canRefresh)
                .help("Refresh repository")
            }
            .foregroundStyle(AppDesign.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppDesign.glassStroke, lineWidth: 1)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppDesign.textTertiary)

                TextField("Search pull requests", text: $store.pullRequestSearchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppDesign.glassStroke, lineWidth: 1)
            }

            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(store.filteredPullRequests) { pullRequest in
                        Button {
                            store.selectPullRequest(id: pullRequest.id)
                            dismiss()
                        } label: {
                        PullRequestSwitcherRow(
                            pullRequest: pullRequest,
                            isSelected: pullRequest.id == store.selectedPullRequestID
                        )
                        .fullHitArea()
                    }
                        .buttonStyle(.plain)
                    }

                    if store.filteredPullRequests.isEmpty {
                        Text("No pull requests match that search")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppDesign.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                    }
                }
            }
            .frame(maxHeight: 250)
        }
        .padding(6)
        .frame(width: 344)
        .background(AppDesign.glassFillStrong)
        .preferredColorScheme(.dark)
    }
}

private struct PullRequestSwitcherRow: View {
    let pullRequest: GitHubPullRequest
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(AppDesign.statusOpen)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("#\(pullRequest.number)")
                        .foregroundStyle(AppDesign.textSecondary)

                    Text(pullRequest.title)
                        .foregroundStyle(AppDesign.textPrimary)
                        .lineLimit(1)

                    PullRequestStatusBadge(pullRequest: pullRequest, compact: true)
                }
                .font(.system(size: 13, weight: .semibold))

                Text("\(pullRequest.user.login) wants to merge \(pullRequest.head.ref) into \(pullRequest.base.ref)")
                    .font(.system(size: 11))
                    .foregroundStyle(AppDesign.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(AppDesign.accent)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
        .background(isSelected ? AppDesign.accentSoft : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fullHitArea()
    }
}

private struct PullRequestContextStrip: View {
    @Bindable var store: PullRequestStore
    let pullRequest: GitHubPullRequest
    let summary: (files: Int, additions: Int, deletions: Int, lines: Int)

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    BranchPill(text: pullRequest.head.ref)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppDesign.textTertiary)

                    BranchPill(text: pullRequest.base.ref)
                }

                Text("Opened by \(pullRequest.user.login) · updated \(pullRequest.updatedAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 11))
                    .foregroundStyle(AppDesign.textSecondary)
            }

            PullRequestStatusBadge(pullRequest: pullRequest)

            Spacer()

            MetricChip(title: "Files", value: "\(summary.files)", systemImage: "doc.on.doc", tint: AppDesign.textSecondary)
            MetricChip(value: "+\(summary.additions)", systemImage: "plus", tint: AppDesign.statusOpen)
            MetricChip(value: "-\(summary.deletions)", systemImage: "minus", tint: AppDesign.deletion)
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
        .background(AppDesign.glassFill)
        .overlay(alignment: .bottom) { HairlineDivider() }
        .liquidGlassPanel(cornerRadius: 0)
    }
}

private struct PullRequestStatusBadge: View {
    let pullRequest: GitHubPullRequest
    var compact = false

    private var status: PullRequestDisplayStatus {
        PullRequestDisplayStatus(pullRequest: pullRequest)
    }

    var body: some View {
        HStack(spacing: compact ? 0 : 5) {
            if !compact {
                Image(systemName: status.systemImage)
                    .font(.system(size: 10, weight: .bold))
            }

            Text(status.title)
                .lineLimit(1)
        }
        .font(.system(size: compact ? 10 : 11, weight: .semibold))
        .foregroundStyle(status.color)
        .padding(.horizontal, compact ? 6 : 8)
        .frame(height: compact ? 18 : 22)
        .background(status.color.opacity(0.14), in: Capsule())
    }
}

private enum PullRequestDisplayStatus {
    case draft
    case ready
    case conflict
    case blocked
    case open

    init(pullRequest: GitHubPullRequest) {
        if pullRequest.draft {
            self = .draft
            return
        }

        switch pullRequest.mergeStateStatus?.uppercased() {
        case "DIRTY":
            self = .conflict
        case "BLOCKED", "BEHIND":
            self = .blocked
        case "CLEAN", "HAS_HOOKS", "UNSTABLE":
            self = .ready
        default:
            self = .open
        }
    }

    var title: String {
        switch self {
        case .draft: "Draft"
        case .ready: "Ready"
        case .conflict: "Conflict"
        case .blocked: "Blocked"
        case .open: "Open"
        }
    }

    var systemImage: String {
        switch self {
        case .draft: "pencil"
        case .ready: "checkmark.circle"
        case .conflict: "exclamationmark.triangle"
        case .blocked: "minus.circle"
        case .open: "circle"
        }
    }

    var color: Color {
        switch self {
        case .draft:
            AppDesign.textSecondary
        case .ready:
            AppDesign.statusOpen
        case .conflict:
            AppDesign.deletion
        case .blocked:
            Color(hex: 0xD29922)
        case .open:
            AppDesign.accent
        }
    }
}

private struct ViewedToggle: View {
    let isOn: Bool
    let count: Int
    let total: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? AppDesign.accent : AppDesign.textSecondary)

                Text("Viewed")
                    .foregroundStyle(AppDesign.textSecondary)

                Text("\(count) / \(total)")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(AppDesign.textPrimary)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isOn ? AppDesign.accent : AppDesign.glassStroke, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .help("Toggle viewed for the selected file")
    }
}

private struct BranchPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.branch")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppDesign.textSecondary)

            Text(text)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(AppDesign.glassStroke, lineWidth: 1)
        }
    }
}

private struct MetricChip: View {
    var title: String?
    let value: String
    let systemImage: String
    let tint: Color
    var selected = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))

            if let title {
                Text(title)
                    .foregroundStyle(AppDesign.textSecondary)
            }

            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .font(.system(size: 12))
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(selected ? AppDesign.accentSoft : AppDesign.glassFill, in: Capsule())
        .overlay {
            Capsule()
                .stroke(selected ? AppDesign.accent : AppDesign.glassStroke, lineWidth: 1)
        }
    }
}

private struct ViewModeControl: View {
    @Binding var selection: DiffViewMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(DiffViewMode.allCases) { mode in
                Button {
                    selection = mode
                } label: {
                    Label(mode.rawValue, systemImage: mode == .split ? "rectangle.split.2x1" : "rectangle.grid.1x2")
                        .foregroundStyle(selection == mode ? AppDesign.textPrimary : AppDesign.textSecondary)
                        .padding(.horizontal, 11)
                        .frame(height: 24)
                        .background(selection == mode ? AppDesign.glassFillStrong : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .fullHitArea()
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(2)
        .frame(width: 168)
        .frame(height: 28)
        .designGlass(cornerRadius: 8, interactive: true)
    }
}

private struct AvatarView: View {
    let initials: String

    var body: some View {
        Text(initials)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x5AC8FA), AppDesign.accent],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: Circle()
            )
    }
}

private struct LoadingWorkspace: View {
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppDesign.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppDesign.windowBackground)
    }
}

private struct OnboardingWorkspace: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        VStack {
            Spacer()

            VStack(spacing: 18) {
                Image(systemName: "arrow.triangle.pull")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0x5AC8FA), AppDesign.accent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )

                VStack(spacing: 6) {
                    Text("Review pull requests")
                        .font(.system(size: 18, weight: .semibold))

                    Text("Open a repository to inspect its open pull requests and review files in a fast, desktop diff space.")
                        .font(.system(size: 12))
                        .foregroundStyle(AppDesign.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }

                TextField("owner / repository", text: $store.repositoryText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppDesign.glassStroke, lineWidth: 1)
                    }
                    .onSubmit {
                        Task { await store.refreshPullRequests() }
                    }

                Button {
                    Task { await store.refreshPullRequests() }
                } label: {
                    Label("Open repository", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(!store.canRefresh)

                Label("Requires GitHub CLI authentication", systemImage: "checkmark.seal")
                    .font(.system(size: 11))
                    .foregroundStyle(AppDesign.statusOpen)

                if case .failed(let message) = store.pullRequestPhase {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(AppDesign.deletion)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(40)
            .frame(width: 480)
            .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppDesign.glassStroke, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 50, y: 18)
            .liquidGlassPanel(cornerRadius: 22)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppDesign.windowBackground)
    }
}

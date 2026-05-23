import SwiftUI

struct SettingsView: View {
    @Bindable var store: PullRequestStore
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            SettingsTitleBar()

            HStack(spacing: 0) {
                SettingsSidebar(selectedTab: $selectedTab)
                    .frame(width: 200)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(selectedTab.title)
                            .font(.system(size: 20, weight: .bold))

                        SettingsTabContent(store: store, selectedTab: selectedTab)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollContentBackground(.hidden)
                .background(AppDesign.windowBackground)
            }
        }
        .frame(width: 780, height: 740)
        .background(AppDesign.windowBackground)
        .foregroundStyle(AppDesign.textPrimary)
        .preferredColorScheme(.dark)
        .task {
            if store.authenticatedUser == nil {
                await store.refreshAuthenticatedUser()
            }
        }
    }
}

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case diffViewer = "Diff Viewer"
    case appearance = "Appearance"
    case shortcuts = "Shortcuts"
    case about = "About"

    var id: String { rawValue }
    var title: String { rawValue }

    var iconName: String {
        switch self {
        case .general: "gearshape"
        case .diffViewer: "arrow.triangle.branch"
        case .appearance: "paintpalette"
        case .shortcuts: "command"
        case .about: "info.circle"
        }
    }
}

private struct SettingsTabContent: View {
    @Bindable var store: PullRequestStore
    let selectedTab: SettingsTab

    var body: some View {
        switch selectedTab {
        case .general:
            general
        case .diffViewer:
            diffViewer
        case .appearance:
            appearance
        case .shortcuts:
            shortcuts
        case .about:
            about
        }
    }

    private var general: some View {
        VStack(spacing: 20) {
            SettingsSection(title: "ACCOUNT") {
                SettingsRow(title: "GitHub account") {
                    AccountSummary(store: store)
                }

                SettingsDivider()

                SettingsRow(
                    title: "GitHub CLI",
                    subtitle: "Sign-in is handled by the gh CLI. No access token required."
                ) {
                    GitHubCLIStatus(phase: store.authenticatedUserPhase)
                }

                SettingsDivider()

                SettingsRow(title: "Default repository") {
                    TextField("owner/repository", text: $store.repositoryText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(width: 190, height: 30)
                        .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(AppDesign.glassStroke, lineWidth: 1)
                        }
                }
            }
        }
    }

    private var diffViewer: some View {
        VStack(spacing: 20) {
            SettingsSection(title: "DIFF VIEWER") {
                SettingsRow(title: "Default view") {
                    Picker("", selection: $store.diffViewMode) {
                        ForEach(DiffViewMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                SettingsDivider()

                SettingsRow(title: "Editor font size") {
                    Stepper(value: $store.editorFontSize, in: 10...18) {
                        Text("\(store.editorFontSize) pt")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(width: 112)
                }

                SettingsDivider()

                SettingsRow(
                    title: "Sync split horizontal scroll",
                    subtitle: "Scroll both split panes horizontally together."
                ) {
                    Toggle("", isOn: $store.syncSplitHorizontalScroll)
                        .labelsHidden()
                }

                SettingsDivider()

                SettingsRow(
                    title: "Collapse unchanged regions",
                    subtitle: "Hide context beyond 8 lines around each change."
                ) {
                    Toggle("", isOn: $store.collapseUnchangedRegions)
                        .labelsHidden()
                }
            }

            SettingsSection(title: "PERFORMANCE") {
                SettingsRow(
                    title: "Virtualize large files",
                    subtitle: "Render only the visible lines for diffs over 2,000 lines."
                ) {
                    Toggle("", isOn: $store.virtualizeLargeFiles)
                        .labelsHidden()
                }
            }
        }
    }

    private var appearance: some View {
        SettingsSection(title: "APPEARANCE") {
            SettingsRow(title: "Color scheme", subtitle: "The Pencil design uses the dark Liquid Glass treatment.") {
                Text("Dark")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            SettingsDivider()

            SettingsRow(title: "Syntax theme") {
                Text("GitHub Dark")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
    }

    private var shortcuts: some View {
        SettingsSection(title: "SHORTCUTS") {
            ShortcutRow(command: "Refresh Pull Requests", shortcut: "⌘R")
            SettingsDivider()
            ShortcutRow(command: "Open Settings", shortcut: "⌘,")
            SettingsDivider()
            ShortcutRow(command: "Search Current Diff", shortcut: "Toolbar search")
        }
    }

    private var about: some View {
        SettingsSection(title: "ABOUT") {
            SettingsRow(title: "GitHub Diff Viewer", subtitle: "A native macOS pull request diff viewer.") {
                Text("macOS 26")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppDesign.textSecondary)
            }

            SettingsDivider()

            SettingsRow(title: "Repository") {
                Text(store.repositoryText)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(AppDesign.textSecondary)
            }
        }
    }
}

private struct SettingsTitleBar: View {
    var body: some View {
        HStack(spacing: 10) {
            Color.clear
                .frame(width: 68)

            Spacer()

            Text("Settings")
                .font(.system(size: 13, weight: .semibold))

            Spacer()

            Color.clear
                .frame(width: 68)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(AppDesign.glassFill)
        .overlay(alignment: .bottom) { HairlineDivider() }
        .liquidGlassPanel(cornerRadius: 0)
    }
}

private struct SettingsSidebar: View {
    @Binding var selectedTab: SettingsTab

    var body: some View {
        VStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 15)

                        Text(tab.title)
                            .font(.system(size: 13, weight: selectedTab == tab ? .semibold : .medium))

                        Spacer()
                    }
                    .foregroundStyle(selectedTab == tab ? .white : AppDesign.textPrimary)
                    .padding(.horizontal, 9)
                    .frame(height: 34)
                    .background(selectedTab == tab ? AppDesign.accent : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .fullHitArea()
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
        .padding(10)
        .background(AppDesign.sidebarBackground)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(AppDesign.hairline)
                .frame(width: 1)
        }
    }
}

private struct AccountSummary: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        HStack(spacing: 9) {
            SettingsAvatar(initials: store.authenticatedUser?.initials ?? "GH")

            VStack(alignment: .leading, spacing: 1) {
                Text(store.authenticatedUser?.login ?? "Not signed in")
                    .font(.system(size: 13, weight: .semibold))

                if let name = store.authenticatedUser?.name, !name.isEmpty {
                    Text(name)
                        .font(.system(size: 11))
                        .foregroundStyle(AppDesign.textSecondary)
                }
            }

            if store.authenticatedUser != nil {
                ConnectedBadge()
            }
        }
    }
}

private struct GitHubCLIStatus: View {
    let phase: LoadingPhase

    var body: some View {
        switch phase {
        case .loading:
            ProgressView()
                .controlSize(.small)
        case .failed:
            Label("Needs login", systemImage: "exclamationmark.triangle")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppDesign.deletion)
        case .idle:
            Label("Authenticated", systemImage: "checkmark.seal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppDesign.statusOpen)
        }
    }
}

private struct ShortcutRow: View {
    let command: String
    let shortcut: String

    var body: some View {
        SettingsRow(title: command) {
            Text(shortcut)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(AppDesign.textSecondary)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(AppDesign.glassFillStrong, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(AppDesign.textTertiary)

            VStack(spacing: 0) {
                content
            }
            .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppDesign.glassStroke, lineWidth: 1)
            }
            .liquidGlassPanel(cornerRadius: 12)
        }
    }
}

private struct SettingsRow<Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(AppDesign.textSecondary)
                        .lineLimit(2)
                        .frame(maxWidth: 330, alignment: .leading)
                }
            }

            Spacer()

            accessory
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity)
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppDesign.hairline)
            .frame(height: 1)
    }
}

private struct SettingsAvatar: View {
    let initials: String

    var body: some View {
        Text(initials)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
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

private struct ConnectedBadge: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(AppDesign.statusOpen)
                .frame(width: 5, height: 5)

            Text("Connected")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(AppDesign.statusOpen)
        .padding(.horizontal, 8)
        .frame(height: 20)
        .background(AppDesign.statusOpen.opacity(0.14), in: Capsule())
    }
}

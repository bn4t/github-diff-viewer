import SwiftUI

struct FileTreeView: View {
    let files: [DiffFile]
    @Binding var searchText: String
    @Binding var selectedFileID: DiffFile.ID?
    @State private var selectedFileScrollTask: Task<Void, Never>?

    // Derived tree data is expensive to build (tree construction + recursive
    // width estimation) and only depends on `files`. Cache it in state and
    // rebuild only when the file set changes — never on every body pass or on
    // selection changes. Rebuilding here used to run on every scroll-driven
    // selection update and was a major source of scroll stalls.
    @State private var rows: [FlatTreeRow] = []
    @State private var contentWidth: CGFloat = 304

    var body: some View {
        VStack(spacing: 0) {
            header
            searchField

            if files.isEmpty {
                EmptyFileTree(isFiltering: !searchText.isEmpty)
            } else {
                ScrollViewReader { proxy in
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(spacing: 1) {
                            ForEach(rows) { row in
                                FileTreeRowView(
                                    row: row,
                                    isSelected: row.fileID != nil && row.fileID == selectedFileID,
                                    onSelect: { if let id = row.fileID { selectedFileID = id } }
                                )
                                .equatable()
                                .id(row.id)
                            }
                        }
                        .frame(width: contentWidth, alignment: .topLeading)
                        .padding(6)
                    }
                    .defaultScrollAnchor(.topLeading)
                    .scrollContentBackground(.hidden)
                    .onChange(of: selectedFileID) { _, newValue in
                        selectedFileScrollTask?.cancel()
                        guard let newValue else { return }
                        selectedFileScrollTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(320))
                            guard !Task.isCancelled else { return }
                            proxy.scrollTo(newValue, anchor: .leading)
                        }
                    }
                    .onDisappear {
                        selectedFileScrollTask?.cancel()
                    }
                }
            }
        }
        .background(AppDesign.sidebarBackground)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(AppDesign.hairline)
                .frame(width: 1)
        }
        .task(id: files.map(\.id)) {
            rebuild()
        }
    }

    private func rebuild() {
        let nodes = FileTreeBuilder.build(from: files)
        let filesByID = Dictionary(uniqueKeysWithValues: files.map { ($0.id, $0) })
        var flat: [FlatTreeRow] = []
        flat.reserveCapacity(files.count * 2)
        FlatTreeRow.flatten(nodes, depth: 0, filesByID: filesByID, into: &flat)
        rows = flat

        let treeWidth = flat.reduce(CGFloat(0)) { widest, row in
            let metricsWidth: CGFloat = row.isFile ? 62 : 0
            let disclosureWidth: CGFloat = row.hasChildren ? 14 : 0
            let rowWidth = CGFloat(8 + row.depth * 16)
                + disclosureWidth + 18
                + CGFloat(row.name.count) * 7.2
                + metricsWidth + 12
            return max(widest, rowWidth)
        } + 20
        let pathWidth = CGFloat(files.map(\.path.count).max() ?? 0) * 7.2 + 96
        contentWidth = max(304, min(treeWidth, pathWidth))
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("CHANGED FILES")
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(AppDesign.textTertiary)

            Spacer()

            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppDesign.textTertiary)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
        .overlay(alignment: .bottom) { HairlineDivider() }
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppDesign.textTertiary)

            TextField("Search files", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(AppDesign.textPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .fullHitArea()
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppDesign.textTertiary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AppDesign.glassStroke, lineWidth: 1)
        }
        .padding([.horizontal, .top], 8)
        .padding(.bottom, 6)
    }
}

// A pre-flattened tree row carrying everything the row view needs to draw,
// so rows depend on no shared dictionary and can be compared cheaply.
private struct FlatTreeRow: Identifiable, Equatable {
    let id: String
    let name: String
    let path: String
    let depth: Int
    let isFile: Bool
    let hasChildren: Bool
    let fileID: DiffFile.ID?
    let additions: Int
    let deletions: Int
    let status: String

    static func flatten(
        _ nodes: [FileTreeNode],
        depth: Int,
        filesByID: [DiffFile.ID: DiffFile],
        into rows: inout [FlatTreeRow]
    ) {
        for node in nodes {
            let file = node.fileID.flatMap { filesByID[$0] }
            rows.append(
                FlatTreeRow(
                    id: node.fileID ?? node.id,
                    name: node.name,
                    path: node.path,
                    depth: depth,
                    isFile: node.isFile,
                    hasChildren: node.children != nil,
                    fileID: node.fileID,
                    additions: file?.additions ?? 0,
                    deletions: file?.deletions ?? 0,
                    status: file?.status ?? ""
                )
            )
            if let children = node.children {
                flatten(children, depth: depth + 1, filesByID: filesByID, into: &rows)
            }
        }
    }
}

// Equatable so SwiftUI skips re-rendering rows whose content and selection are
// unchanged. Without this, a single selection change re-rendered all 500+ rows.
private struct FileTreeRowView: View, Equatable {
    let row: FlatTreeRow
    let isSelected: Bool
    let onSelect: () -> Void

    nonisolated static func == (lhs: FileTreeRowView, rhs: FileTreeRowView) -> Bool {
        lhs.row == rhs.row && lhs.isSelected == rhs.isSelected
    }

    var body: some View {
        let _ = Telem.tick("sidebar.node")
        Button(action: onSelect) {
            HStack(spacing: 6) {
                if row.hasChildren {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppDesign.textTertiary)
                }

                Image(systemName: row.isFile ? fileIcon : "folder")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(row.isFile ? iconColor : AppDesign.textSecondary)
                    .frame(width: 14)

                Text(row.name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : (row.isFile ? .medium : .semibold)))
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? AppDesign.textPrimary : (row.isFile ? AppDesign.textSecondary : AppDesign.textPrimary))

                Spacer(minLength: 4)

                if row.isFile {
                    HStack(spacing: 5) {
                        if row.additions > 0 {
                            Text("+\(row.additions)")
                                .foregroundStyle(AppDesign.statusOpen)
                        }

                        if row.deletions > 0 {
                            Text("-\(row.deletions)")
                                .foregroundStyle(AppDesign.deletion)
                        }
                    }
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))

                    StatusBadge(status: row.status)
                }
            }
            .padding(.leading, CGFloat(8 + row.depth * 16))
            .padding(.trailing, 10)
            .frame(height: 28)
            .frame(maxWidth: .infinity)
            .background(isSelected ? AppDesign.accentSoft : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(AppDesign.accent, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(row.path)
    }

    private var fileIcon: String {
        switch URL(fileURLWithPath: row.name).pathExtension.lowercased() {
        case "md", "txt":
            "doc.text"
        default:
            "doc"
        }
    }

    private var iconColor: Color {
        isSelected ? AppDesign.accent : AppDesign.textSecondary
    }
}

private struct StatusBadge: View {
    let status: String

    var body: some View {
        Text(label)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(color)
            .frame(width: 16, height: 16)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var label: String {
        switch status {
        case "added":
            "A"
        case "removed":
            "D"
        case "renamed":
            "R"
        default:
            "M"
        }
    }

    private var color: Color {
        switch status {
        case "added":
            AppDesign.statusOpen
        case "removed":
            AppDesign.deletion
        case "renamed":
            Color(hex: 0xD29922)
        default:
            Color(hex: 0xD29922)
        }
    }
}

private struct EmptyFileTree: View {
    let isFiltering: Bool

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 22))
                .foregroundStyle(AppDesign.textTertiary)

            Text(isFiltering ? "No matching files" : "No changed files")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppDesign.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

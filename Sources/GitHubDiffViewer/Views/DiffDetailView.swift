import AppKit
import SwiftUI

struct DiffDetailView: View {
    let files: [DiffFile]
    let reviewComments: [PullRequestReviewComment]
    let phase: LoadingPhase
    let viewMode: DiffViewMode
    let syncSplitHorizontalScroll: Bool
    @Binding var selectedFileID: DiffFile.ID?
    let viewedFileIDs: Set<DiffFile.ID>
    let onToggleViewed: (DiffFile.ID) -> Void

    var body: some View {
        Group {
            if case .failed(let message) = phase {
                DiffUnavailableView(title: "Could Not Load Diff", message: message, systemImage: "exclamationmark.triangle")
            } else if case .loading(let message) = phase {
                LoadingDiffView(message: message)
            } else if !files.isEmpty {
                ContinuousDiffView(
                    files: files,
                    reviewComments: reviewComments,
                    viewMode: viewMode,
                    syncSplitHorizontalScroll: syncSplitHorizontalScroll,
                    selectedFileID: $selectedFileID,
                    viewedFileIDs: viewedFileIDs,
                    onToggleViewed: onToggleViewed
                )
            } else {
                DiffUnavailableView(title: "Select a File", message: "Choose a changed file from the left sidebar.", systemImage: "doc.text.magnifyingglass")
            }
        }
        .background(AppDesign.codeBackground)
    }
}

private struct ContinuousDiffView: View {
    let files: [DiffFile]
    let reviewComments: [PullRequestReviewComment]
    let viewMode: DiffViewMode
    let syncSplitHorizontalScroll: Bool
    @Binding var selectedFileID: DiffFile.ID?
    let viewedFileIDs: Set<DiffFile.ID>
    let onToggleViewed: (DiffFile.ID) -> Void
    @State private var isSyncingSelectionFromScroll = false
    @State private var scrollSelectionTask: Task<Void, Never>?
    @State private var preparedFiles: [DiffFile.ID: PreparedDiffFile] = [:]
    @State private var preparingIDs: Set<DiffFile.ID> = []

    private var commentsByPath: [String: [PullRequestReviewComment]] {
        Dictionary(grouping: reviewComments, by: \.path)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(files) { file in
                        DiffFileSection(
                            file: file,
                            preparedFile: preparedFile(for: file),
                            viewMode: viewMode,
                            syncSplitHorizontalScroll: syncSplitHorizontalScroll,
                            isViewed: viewedFileIDs.contains(file.id),
                            onSelect: {
                                scrollSelectionTask?.cancel()
                                selectedFileID = file.id
                            },
                            onToggleViewed: { onToggleViewed(file.id) }
                        )
                        .id(file.id)
                        .onAppear {
                            prepareFiles(around: file.id)
                            guard selectedFileID != file.id else { return }
                            scrollSelectionTask?.cancel()
                            scrollSelectionTask = Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(320))
                                guard !Task.isCancelled, selectedFileID != file.id else { return }
                                isSyncingSelectionFromScroll = true
                                selectedFileID = file.id
                            }
                        }
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollContentBackground(.hidden)
            .onChange(of: selectedFileID) { _, newValue in
                if isSyncingSelectionFromScroll {
                    isSyncingSelectionFromScroll = false
                    return
                }
                guard let newValue else { return }
                withAnimation(.snappy(duration: 0.16)) {
                    proxy.scrollTo(newValue, anchor: .top)
                }
            }
            .onDisappear {
                scrollSelectionTask?.cancel()
            }
            .task(id: files.map(\.id)) {
                prepareFiles(around: selectedFileID ?? files.first?.id)
            }
        }
    }

    private func preparedFile(for file: DiffFile) -> PreparedDiffFile {
        // Never highlight on the main thread. On a cache miss return a cheap,
        // unhighlighted placeholder; the background prep below swaps in the
        // highlighted version. This keeps `body` evaluation off the expensive
        // tokenizer even when scrolling outpaces preparation.
        preparedFiles[file.id]
            ?? PreparedDiffFile(file: file, reviewComments: commentsByPath[file.path, default: []], highlighted: false)
    }

    private func prepareFiles(around fileID: DiffFile.ID?) {
        guard let fileID,
              let index = files.firstIndex(where: { $0.id == fileID }) else { return }
        let commentsByPath = commentsByPath
        let candidates = files[index..<min(files.count, index + 10)]
            .filter { preparedFiles[$0.id] == nil && !preparingIDs.contains($0.id) }
        guard !candidates.isEmpty else { return }

        // Do NOT cancel in-flight prep on each appear — during scrolling that
        // throws away results before they commit, so the cache never warms and
        // every frame falls back to synchronous main-thread highlighting.
        // Instead dedupe via `preparingIDs` and commit each file the moment it
        // is ready, so progress always sticks.
        for candidate in candidates { preparingIDs.insert(candidate.id) }
        // Detached so the highlighting runs OFF the main actor — a plain `Task {}`
        // would inherit this view's @MainActor and tokenize on the main thread.
        Task.detached(priority: .utility) {
            for file in candidates {
                let prepared = PreparedDiffFile(file: file, reviewComments: commentsByPath[file.path, default: []])
                await MainActor.run {
                    preparedFiles[file.id] = prepared
                    preparingIDs.remove(file.id)
                }
            }
        }
    }
}

private struct DiffFileSection: View {
    let file: DiffFile
    let preparedFile: PreparedDiffFile
    let viewMode: DiffViewMode
    let syncSplitHorizontalScroll: Bool
    let isViewed: Bool
    let onSelect: () -> Void
    let onToggleViewed: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DiffFileHeader(file: file, isViewed: isViewed, onSelect: onSelect, onToggleViewed: onToggleViewed)
            DiffLineList(preparedFile: preparedFile, viewMode: viewMode, syncSplitHorizontalScroll: syncSplitHorizontalScroll)
        }
        .background(AppDesign.codeBackground)
    }
}

private struct DiffFileHeader: View {
    let file: DiffFile
    let isViewed: Bool
    let onSelect: () -> Void
    let onToggleViewed: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppDesign.textSecondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(file.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)

                Text(file.directory.isEmpty ? file.path : file.directory)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(AppDesign.textTertiary)
                    .lineLimit(1)
            }

            StatusLabel(status: file.status)

            Spacer()

            Label("\(file.additions)", systemImage: "plus")
                .foregroundStyle(AppDesign.statusOpen)

            Label("\(file.deletions)", systemImage: "minus")
                .foregroundStyle(AppDesign.deletion)

            Button(action: onToggleViewed) {
                HStack(spacing: 7) {
                    Image(systemName: isViewed ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isViewed ? AppDesign.accent : AppDesign.textSecondary)

                    Text("Viewed")
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isViewed ? AppDesign.accent : AppDesign.glassStroke, lineWidth: 1)
                }
                .fullHitArea()
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 12, weight: .semibold))
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(AppDesign.glassFill)
        .overlay(alignment: .bottom) { HairlineDivider() }
        .liquidGlassPanel(cornerRadius: 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }
}

private struct PreparedDiffFile: Sendable {
    let file: DiffFile
    let reviewComments: [PullRequestReviewComment]
    let lines: [PreparedDiffLine]
    let splitRows: [SplitDiffRow]
    let commentsByLineID: [DiffLine.ID: [PullRequestReviewComment]]
    let commentsByRowID: [Int: [PullRequestReviewComment]]
    let highlightByLineID: [DiffLine.ID: AttributedString]
    let maxUnifiedCharacters: Int
    let maxOldCharacters: Int
    let maxNewCharacters: Int
    // false for the cheap placeholder built synchronously on the main thread
    // while the highlighted version is computed off-main. Lets callers know the
    // result is not yet syntax-highlighted.
    let isHighlighted: Bool

    // `highlighted: false` skips syntax highlighting entirely — every line gets
    // a plain AttributedString. Highlighting is the only expensive part of prep
    // (~20ms for a 200-line file), so the placeholder is effectively free and
    // safe to build on the main thread. The real highlighted file is built
    // off-main and swapped in.
    init(file: DiffFile, reviewComments: [PullRequestReviewComment], highlighted: Bool = true) {
        let lines = Telem.measureMain(highlighted ? "prep.lines" : "prep.placeholder") {
            file.lines.map { line in
                PreparedDiffLine(
                    line: line,
                    highlightedContent: highlighted
                        ? SyntaxHighlighter.highlight(line.content, language: file.language, lineKind: line.kind)
                        : AttributedString(line.content.isEmpty ? " " : line.content)
                )
            }
        }
        let splitRows = Telem.measureMain("prep.makeRows") { SplitDiffRow.makeRows(from: file.lines) }

        self.isHighlighted = highlighted
        self.file = file
        self.reviewComments = reviewComments
        self.lines = lines
        self.splitRows = splitRows
        highlightByLineID = Dictionary(
            lines.map { ($0.line.id, $0.highlightedContent) },
            uniquingKeysWith: { first, _ in first }
        )
        commentsByLineID = Dictionary(grouping: reviewComments) { comment in
            file.lines.first { line in
                comment.line == line.newLine || comment.originalLine == line.oldLine
            }?.id ?? -1
        }
        .filter { $0.key >= 0 }
        commentsByRowID = Dictionary(grouping: reviewComments) { comment in
            splitRows.first { row in
                comment.line == row.newLine?.newLine || comment.originalLine == row.oldLine?.oldLine
            }?.id ?? -1
        }
        .filter { $0.key >= 0 }
        maxUnifiedCharacters = file.lines.map(\.content.count).max() ?? 0
        maxOldCharacters = splitRows.map { $0.oldLine?.content.count ?? 0 }.max() ?? 0
        maxNewCharacters = splitRows.map { $0.newLine?.content.count ?? 0 }.max() ?? 0
    }
}

private struct PreparedDiffLine: Identifiable, Sendable {
    var id: DiffLine.ID { line.id }

    let line: DiffLine
    let highlightedContent: AttributedString
}

private struct DiffLineList: View {
    let preparedFile: PreparedDiffFile
    let viewMode: DiffViewMode
    let syncSplitHorizontalScroll: Bool

    private var file: DiffFile { preparedFile.file }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if viewMode == .split {
                    SplitDiffView(
                        rows: preparedFile.splitRows,
                        highlightByLineID: preparedFile.highlightByLineID,
                        syncHorizontalScroll: syncSplitHorizontalScroll,
                        commentsByRowID: preparedFile.commentsByRowID,
                        maxOldCharacters: preparedFile.maxOldCharacters,
                        maxNewCharacters: preparedFile.maxNewCharacters
                    )
                } else {
                    let contentWidth = unifiedContentWidth(viewportWidth: proxy.size.width)
                    ScrollView(.horizontal) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(preparedFile.lines) { preparedLine in
                                VStack(alignment: .leading, spacing: 0) {
                                    UnifiedDiffLineRow(line: preparedLine.line, content: preparedLine.highlightedContent)
                                        .frame(width: contentWidth, alignment: .leading)

                                    ForEach(comments(for: preparedLine.line)) { comment in
                                        ReviewCommentBubble(comment: comment)
                                            .frame(width: contentWidth - DiffLayout.unifiedGutterWidth, alignment: .leading)
                                            .padding(.leading, DiffLayout.unifiedGutterWidth)
                                    }
                                }
                            }
                        }
                        .frame(width: contentWidth, alignment: .topLeading)
                    }
                    .frame(height: contentHeight)
                }
            }
            .scrollContentBackground(.hidden)
            .id(viewMode)
        }
        .frame(height: contentHeight)
    }

    private func unifiedContentWidth(viewportWidth: CGFloat) -> CGFloat {
        let maxCharacters = file.lines.map(\.content.count).max() ?? 0
        let measuredWidth = CGFloat(maxCharacters) * DiffLayout.characterWidth
            + DiffLayout.unifiedGutterWidth
            + DiffLayout.prefixWidth
            + DiffLayout.horizontalPadding
            + 24
        return max(viewportWidth, measuredWidth)
    }

    private var contentHeight: CGFloat {
        Telem.measureMain("layout.height") { computedContentHeight }
    }

    private var computedContentHeight: CGFloat {
        switch viewMode {
        case .split:
            return SplitDiffView.height(for: preparedFile.splitRows, commentsByRowID: preparedFile.commentsByRowID)
        case .unified:
            let lineHeight = CGFloat(preparedFile.lines.count) * DiffLayout.lineHeight
            let renderedCommentCount = preparedFile.lines.reduce(0) { partial, preparedLine in
                let line = preparedLine.line
                return partial + comments(for: line).count
            }
            let commentHeight = CGFloat(renderedCommentCount) * DiffLayout.reviewCommentHeight
            return max(1, lineHeight + commentHeight)
        }
    }

    private func comments(for line: DiffLine) -> [PullRequestReviewComment] {
        preparedFile.commentsByLineID[line.id, default: []]
    }
}

private enum DiffLayout {
    static let lineHeight: CGFloat = 22
    static let reviewCommentHeight: CGFloat = 90
    static let unifiedGutterWidth: CGFloat = 132
    static let splitGutterWidth: CGFloat = 74
    static let prefixWidth: CGFloat = 30
    static let horizontalPadding: CGFloat = 12
    static let characterWidth: CGFloat = 7.4
}

private struct UnifiedDiffLineRow: View {
    let line: DiffLine
    let content: AttributedString

    var body: some View {
        let _ = Telem.tick("rowBody.unified")
        HStack(alignment: .center, spacing: 0) {
            Text(lineNumberText)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(AppDesign.textTertiary)
                .frame(width: DiffLayout.unifiedGutterWidth - 10, height: DiffLayout.lineHeight, alignment: .trailing)
                .padding(.trailing, 10)
                .background(gutterBackground)
                .textSelection(.disabled)

            Text(prefix)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(prefixColor)
                .frame(width: DiffLayout.prefixWidth, height: DiffLayout.lineHeight, alignment: .center)

            Text(content)
                .font(.system(size: 12, design: .monospaced))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.trailing, DiffLayout.horizontalPadding)
                .frame(minWidth: 0, alignment: .leading)

            Spacer(minLength: 0)
        }
        .frame(height: DiffLayout.lineHeight)
        .background(rowBackground)
        .overlay(alignment: .bottom) {
            if line.kind == .hunk {
                HairlineDivider()
            }
        }
    }

    private var lineNumberText: String {
        switch line.kind {
        case .addition:
            line.newLine.map(String.init) ?? ""
        case .deletion:
            line.oldLine.map(String.init) ?? ""
        default:
            if let oldLine = line.oldLine, let newLine = line.newLine {
                "\(oldLine) / \(newLine)"
            } else {
                (line.oldLine ?? line.newLine).map(String.init) ?? ""
            }
        }
    }

    private var prefix: String {
        switch line.kind {
        case .addition:
            "+"
        case .deletion:
            "-"
        case .hunk:
            "@"
        case .note:
            "!"
        case .context:
            " "
        }
    }

    private var prefixColor: Color {
        switch line.kind {
        case .addition:
            AppDesign.statusOpen
        case .deletion:
            AppDesign.deletion
        case .hunk:
            AppDesign.hunkText
        case .note:
            AppDesign.textSecondary
        case .context:
            .clear
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        switch line.kind {
        case .addition:
            AppDesign.additionBackground
        case .deletion:
            AppDesign.deletionBackground
        case .hunk:
            AppDesign.hunkBackground
        case .note:
            AppDesign.textSecondary.opacity(0.08)
        case .context:
            Color.clear
        }
    }

    private var gutterBackground: Color {
        switch line.kind {
        case .addition:
            AppDesign.additionGutter
        case .deletion:
            AppDesign.deletionGutter
        default:
            AppDesign.gutterBackground
        }
    }
}

private struct ReviewCommentBubble: View {
    let comment: PullRequestReviewComment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(AppDesign.accentSoft)
                .frame(width: 24, height: 24)
                .overlay {
                    Text(String(comment.user.login.prefix(1)).uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppDesign.accent)
                }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(comment.user.login)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(AppDesign.textPrimary)

                    if let targetLine = comment.targetLine {
                        Text("line \(targetLine)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AppDesign.textTertiary)
                    }
                }

                Text(comment.body)
                    .font(.system(size: 12))
                    .foregroundStyle(AppDesign.textSecondary)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: DiffLayout.reviewCommentHeight, alignment: .topLeading)
        .background(AppDesign.glassFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AppDesign.accent.opacity(0.28), lineWidth: 1)
        }
        .padding(.vertical, 4)
        .padding(.trailing, 16)
    }
}

private struct SplitDiffView: View {
    let rows: [SplitDiffRow]
    let highlightByLineID: [DiffLine.ID: AttributedString]
    let syncHorizontalScroll: Bool
    let commentsByRowID: [Int: [PullRequestReviewComment]]
    let maxOldCharacters: Int
    let maxNewCharacters: Int
    @State private var horizontalOffset: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let paneWidth = max(320, floor((proxy.size.width - 1) / 2))

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    SplitDiffPane(
                        title: "Previous",
                        rows: rows,
                        side: .old,
                        highlightByLineID: highlightByLineID,
                        paneWidth: paneWidth,
                        maxCharacters: maxOldCharacters,
                        commentsByRowID: commentsByRowID,
                        syncHorizontalScroll: syncHorizontalScroll,
                        horizontalOffset: $horizontalOffset
                    )
                    .frame(width: paneWidth)

                    Rectangle()
                        .fill(AppDesign.hairline)
                        .frame(width: 1)

                    SplitDiffPane(
                        title: "Current",
                        rows: rows,
                        side: .new,
                        highlightByLineID: highlightByLineID,
                        paneWidth: paneWidth,
                        maxCharacters: maxNewCharacters,
                        commentsByRowID: commentsByRowID,
                        syncHorizontalScroll: syncHorizontalScroll,
                        horizontalOffset: $horizontalOffset
                    )
                    .frame(width: paneWidth)
                }
                .frame(minWidth: proxy.size.width, alignment: .topLeading)
            }
            .frame(minWidth: proxy.size.width, minHeight: proxy.size.height, alignment: .topLeading)
        }
    }

    static func height(for rows: [SplitDiffRow], commentsByRowID: [Int: [PullRequestReviewComment]]) -> CGFloat {
        let commentCount = rows.reduce(0) { partial, row in
            partial + commentsByRowID[row.id, default: []].count
        }
        return 24 + CGFloat(rows.count) * DiffLayout.lineHeight + CGFloat(commentCount) * DiffLayout.reviewCommentHeight
    }
}

private struct SplitDiffPane: View {
    let title: String
    let rows: [SplitDiffRow]
    let side: SplitDiffCell.Side
    let highlightByLineID: [DiffLine.ID: AttributedString]
    let paneWidth: CGFloat
    let maxCharacters: Int
    let commentsByRowID: [Int: [PullRequestReviewComment]]
    let syncHorizontalScroll: Bool
    @Binding var horizontalOffset: CGFloat

    private var contentWidth: CGFloat {
        let measuredWidth = CGFloat(maxCharacters) * DiffLayout.characterWidth + DiffLayout.prefixWidth + DiffLayout.horizontalPadding + 24
        return max(measuredWidth, paneWidth - DiffLayout.splitGutterWidth)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            LazyVStack(alignment: .leading, spacing: 0) {
                SplitDiffGutterHeader()

                ForEach(rows) { row in
                    SplitDiffGutterCell(line: side == .old ? row.oldLine : row.newLine, side: side)

                    if !commentsByRowID[row.id, default: []].isEmpty {
                        Rectangle()
                            .fill(AppDesign.codeBackground)
                            .frame(height: CGFloat(commentsByRowID[row.id, default: []].count) * DiffLayout.reviewCommentHeight)
                    }
                }
            }
            .frame(width: DiffLayout.splitGutterWidth)

            Group {
                if syncHorizontalScroll {
                    SyncedHorizontalScrollView(offset: $horizontalOffset) {
                        splitContent
                    }
                } else {
                    ScrollView(.horizontal) {
                        splitContent
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(width: max(0, paneWidth - DiffLayout.splitGutterWidth))
        }
    }

    private var splitContent: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            SplitDiffPaneHeader(title: title)
                .frame(width: contentWidth, alignment: .leading)

            ForEach(rows) { row in
                let line = side == .old ? row.oldLine : row.newLine
                SplitDiffContentCell(
                    line: line,
                    side: side,
                    highlight: line.flatMap { highlightByLineID[$0.id] } ?? AttributedString(" ")
                )
                .frame(width: contentWidth, alignment: .leading)

                if !commentsByRowID[row.id, default: []].isEmpty {
                    if side == .new {
                        ForEach(commentsByRowID[row.id, default: []]) { comment in
                            ReviewCommentBubble(comment: comment)
                                .frame(width: contentWidth - DiffLayout.prefixWidth, alignment: .leading)
                                .padding(.leading, DiffLayout.prefixWidth)
                        }
                    } else {
                        Color.clear
                            .frame(width: contentWidth, height: CGFloat(commentsByRowID[row.id, default: []].count) * DiffLayout.reviewCommentHeight)
                    }
                }
            }
        }
        .frame(width: contentWidth, alignment: .leading)
    }
}

private struct SplitDiffPaneHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(AppDesign.textTertiary)
            .padding(.leading, DiffLayout.prefixWidth)
            .frame(height: 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppDesign.gutterBackground)
            .overlay(alignment: .bottom) { HairlineDivider() }
    }
}

private struct SyncedHorizontalScrollView<Content: View>: NSViewRepresentable {
    @Binding var offset: CGFloat
    let content: Content

    init(offset: Binding<CGFloat>, @ViewBuilder content: () -> Content) {
        _offset = offset
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(offset: $offset)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.contentView.postsBoundsChangedNotifications = true

        let hostingView = NSHostingView(rootView: content)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = hostingView

        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.boundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )

        context.coordinator.scrollView = scrollView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let hostingView = scrollView.documentView as? NSHostingView<Content> {
            hostingView.rootView = content
            Telem.measureMain("syncScroll.fittingSize") {
                hostingView.setFrameSize(hostingView.fittingSize)
            }
        }

        let current = scrollView.contentView.bounds.origin.x
        if abs(current - offset) > 0.5 {
            context.coordinator.isProgrammaticScroll = true
            scrollView.contentView.scroll(to: NSPoint(x: offset, y: 0))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            context.coordinator.isProgrammaticScroll = false
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    final class Coordinator: NSObject {
        @Binding var offset: CGFloat
        weak var scrollView: NSScrollView?
        var isProgrammaticScroll = false

        init(offset: Binding<CGFloat>) {
            _offset = offset
        }

        @MainActor
        @objc func boundsDidChange(_ notification: Notification) {
            guard !isProgrammaticScroll,
                  let clipView = notification.object as? NSClipView else { return }
            offset = clipView.bounds.origin.x
        }
    }
}

private struct SplitDiffGutterHeader: View {
    var body: some View {
        Rectangle()
            .fill(AppDesign.gutterBackground)
            .frame(width: DiffLayout.splitGutterWidth, height: 24)
            .overlay(alignment: .bottom) { HairlineDivider() }
    }
}

private struct SplitDiffGutterCell: View {
    let line: DiffLine?
    let side: SplitDiffCell.Side

    var body: some View {
        let _ = Telem.tick("rowBody.gutter")
        Text(lineNumber)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(AppDesign.textTertiary)
            .frame(width: DiffLayout.splitGutterWidth - 10, height: DiffLayout.lineHeight, alignment: .trailing)
            .padding(.trailing, 10)
            .background(gutterBackground)
            .textSelection(.disabled)
    }

    private var lineNumber: String {
        guard let line else { return "" }
        let value = side == .old ? line.oldLine : line.newLine
        return value.map(String.init) ?? ""
    }

    private var gutterBackground: Color {
        guard let line else { return AppDesign.gutterBackground }
        switch line.kind {
        case .addition:
            return side == .new ? AppDesign.additionGutter : AppDesign.gutterBackground
        case .deletion:
            return side == .old ? AppDesign.deletionGutter : AppDesign.gutterBackground
        default:
            return AppDesign.gutterBackground
        }
    }
}

private struct SplitDiffCell {
    enum Side: Equatable {
        case old
        case new
    }
}

private struct SplitDiffContentCell: View {
    let line: DiffLine?
    let side: SplitDiffCell.Side
    // Precomputed (and cached) highlight from PreparedDiffFile. Never highlight
    // here — this body runs for every visible row on every render.
    let highlight: AttributedString

    var body: some View {
        let _ = Telem.tick("rowBody.split")
        HStack(spacing: 0) {
            Text(prefix)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(prefixColor)
                .frame(width: DiffLayout.prefixWidth, height: DiffLayout.lineHeight, alignment: .center)

            Text(highlight)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(contentColor)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.trailing, DiffLayout.horizontalPadding)
                .frame(minWidth: 0, alignment: .leading)

            Spacer(minLength: 0)
        }
        .frame(height: DiffLayout.lineHeight)
        .background(background)
    }

    private var prefix: String {
        guard let line else { return " " }
        switch line.kind {
        case .addition:
            return side == .new ? "+" : " "
        case .deletion:
            return side == .old ? "-" : " "
        case .hunk:
            return "@"
        case .note:
            return "!"
        case .context:
            return " "
        }
    }

    private var contentColor: Color {
        line == nil ? .clear : AppDesign.textPrimary
    }

    private var prefixColor: Color {
        guard let line else { return .clear }
        switch line.kind {
        case .addition:
            return side == .new ? AppDesign.statusOpen : .clear
        case .deletion:
            return side == .old ? AppDesign.deletion : .clear
        case .hunk:
            return AppDesign.hunkText
        case .note:
            return AppDesign.textSecondary
        case .context:
            return .clear
        }
    }

    private var background: Color {
        guard let line else { return Color.clear }
        switch line.kind {
        case .addition:
            return side == .new ? AppDesign.additionBackground : Color.clear
        case .deletion:
            return side == .old ? AppDesign.deletionBackground : Color.clear
        case .hunk:
            return AppDesign.hunkBackground
        case .note:
            return AppDesign.textSecondary.opacity(0.08)
        case .context:
            return Color.clear
        }
    }

}

private struct SplitDiffRow: Identifiable, Sendable {
    let id: Int
    let oldLine: DiffLine?
    let newLine: DiffLine?

    static func makeRows(from lines: [DiffLine]) -> [SplitDiffRow] {
        var rows: [SplitDiffRow] = []
        var pendingDeletions: [DiffLine] = []
        var nextID = 0

        func appendPair(old: DiffLine?, new: DiffLine?) {
            rows.append(SplitDiffRow(id: nextID, oldLine: old, newLine: new))
            nextID += 1
        }

        func flushDeletions() {
            for deletion in pendingDeletions {
                appendPair(old: deletion, new: nil)
            }
            pendingDeletions.removeAll()
        }

        for line in lines {
            switch line.kind {
            case .deletion:
                pendingDeletions.append(line)
            case .addition:
                if pendingDeletions.isEmpty {
                    appendPair(old: nil, new: line)
                } else {
                    appendPair(old: pendingDeletions.removeFirst(), new: line)
                }
            case .context, .hunk, .note:
                flushDeletions()
                appendPair(old: line, new: line)
            }
        }

        flushDeletions()
        return rows
    }
}

private struct StatusLabel: View {
    let status: String

    var body: some View {
        Text(status.capitalized)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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

private struct LoadingDiffView: View {
    let message: String

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                ProgressView()
                    .controlSize(.small)

                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppDesign.textSecondary)

                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(AppDesign.glassFill)
            .overlay(alignment: .bottom) { HairlineDivider() }

            Rectangle()
                .fill(AppDesign.accent)
                .frame(height: 3)

            VStack(spacing: 0) {
                ForEach(0..<26, id: \.self) { index in
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(index.isMultiple(of: 7) ? AppDesign.deletionGutter : AppDesign.gutterBackground)
                            .frame(width: 96, height: 22)

                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                            .frame(width: CGFloat([540, 420, 300, 360, 260, 200, 480][index % 7]), height: 9)
                            .padding(.leading, CGFloat([12, 42, 72][index % 3]))

                        Spacer()
                    }
                    .frame(height: 22)
                            .background(index.isMultiple(of: 7) ? AppDesign.deletionBackground : Color.clear)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(AppDesign.codeBackground)
    }
}

private struct DiffUnavailableView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(AppDesign.textTertiary)

            Text(title)
                .font(.system(size: 16, weight: .semibold))

            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(AppDesign.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

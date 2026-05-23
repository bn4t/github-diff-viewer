import SwiftUI

struct DiffWorkspaceView: View {
    @Bindable var store: PullRequestStore

    var body: some View {
        HSplitView {
            if store.isFileSidebarVisible {
                FileTreeView(files: store.filteredDiffFiles, searchText: $store.fileSearchText, selectedFileID: fileSelection)
                    .frame(minWidth: 220, idealWidth: 304, maxWidth: 520)
            }

            DiffDetailView(
                files: store.diffFiles,
                reviewComments: store.reviewComments,
                phase: store.diffPhase,
                viewMode: store.diffViewMode,
                syncSplitHorizontalScroll: store.syncSplitHorizontalScroll,
                selectedFileID: fileSelection,
                viewedFileIDs: store.viewedFileIDs,
                onToggleViewed: { store.toggleFileViewed(id: $0) }
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AppDesign.codeBackground)
    }

    private var fileSelection: Binding<DiffFile.ID?> {
        Binding {
            store.selectedFileID
        } set: { newValue in
            store.selectFile(id: newValue)
        }
    }
}

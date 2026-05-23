import Foundation

enum DiffLineKind: Hashable, Sendable {
    case addition
    case deletion
    case context
    case hunk
    case note
}

struct DiffLine: Identifiable, Hashable, Sendable {
    let id: Int
    let kind: DiffLineKind
    let oldLine: Int?
    let newLine: Int?
    let content: String
}

struct DiffFile: Identifiable, Hashable, Sendable {
    var id: String { path }

    let path: String
    let previousPath: String?
    let status: String
    let additions: Int
    let deletions: Int
    let changes: Int
    let lines: [DiffLine]

    var language: SyntaxLanguage {
        SyntaxLanguage(path: path)
    }

    var displayName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }

    var directory: String {
        let components = path.split(separator: "/")
        guard components.count > 1 else { return "" }
        return components.dropLast().joined(separator: "/")
    }
}

struct FileTreeNode: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let fileID: DiffFile.ID?
    var children: [FileTreeNode]?

    var isFile: Bool {
        fileID != nil
    }
}

enum LoadingPhase: Equatable {
    case idle
    case loading(String)
    case failed(String)
}

extension LoadingPhase {
    var isLoading: Bool {
        if case .loading = self {
            return true
        }
        return false
    }
}

import Foundation

enum FileTreeBuilder {
    static func build(from files: [DiffFile]) -> [FileTreeNode] {
        var root = MutableNode(name: "", path: "")

        for file in files.sorted(by: { $0.path.localizedStandardCompare($1.path) == .orderedAscending }) {
            let components = file.path.split(separator: "/").map(String.init)
            insert(components, file: file, into: &root, basePath: "")
        }

        return root.children
            .sorted(by: sortNodes)
            .map(\.frozen)
    }

    private static func insert(_ components: [String], file: DiffFile, into node: inout MutableNode, basePath: String) {
        guard let first = components.first else { return }
        let path = basePath.isEmpty ? first : "\(basePath)/\(first)"

        if components.count == 1 {
            node.children.append(MutableNode(name: first, path: path, fileID: file.id))
            return
        }

        if let index = node.children.firstIndex(where: { $0.name == first && $0.fileID == nil }) {
            insert(Array(components.dropFirst()), file: file, into: &node.children[index], basePath: path)
        } else {
            var child = MutableNode(name: first, path: path)
            insert(Array(components.dropFirst()), file: file, into: &child, basePath: path)
            node.children.append(child)
        }
    }

    fileprivate static func sortNodes(_ lhs: MutableNode, _ rhs: MutableNode) -> Bool {
        if lhs.fileID == nil, rhs.fileID != nil { return true }
        if lhs.fileID != nil, rhs.fileID == nil { return false }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}

private struct MutableNode {
    let name: String
    let path: String
    var fileID: DiffFile.ID?
    var children: [MutableNode] = []

    var frozen: FileTreeNode {
        FileTreeNode(
            id: path.isEmpty ? "root" : path,
            name: name,
            path: path,
            fileID: fileID,
            children: children.isEmpty ? nil : children.sorted(by: FileTreeBuilder.sortNodes).map(\.frozen)
        )
    }
}

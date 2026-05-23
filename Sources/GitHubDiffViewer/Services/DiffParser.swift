import Foundation

enum DiffParser {
    static func parse(files: [PullRequestFile]) -> [DiffFile] {
        files.map(parse(file:))
    }

    static func parse(file: PullRequestFile) -> DiffFile {
        let patch = file.patch ?? ""
        var lines: [DiffLine] = []
        var oldLine: Int?
        var newLine: Int?
        var identifier = 0

        for rawLine in patch.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            defer { identifier += 1 }

            if rawLine.hasPrefix("@@") {
                let hunk = parseHunkHeader(rawLine)
                oldLine = hunk.oldStart
                newLine = hunk.newStart
                lines.append(DiffLine(id: identifier, kind: .hunk, oldLine: nil, newLine: nil, content: rawLine))
                continue
            }

            if rawLine.hasPrefix("\\ No newline") {
                lines.append(DiffLine(id: identifier, kind: .note, oldLine: nil, newLine: nil, content: rawLine))
                continue
            }

            if rawLine.hasPrefix("+") && !rawLine.hasPrefix("+++") {
                let current = newLine
                lines.append(DiffLine(id: identifier, kind: .addition, oldLine: nil, newLine: current, content: String(rawLine.dropFirst())))
                newLine = increment(newLine)
                continue
            }

            if rawLine.hasPrefix("-") && !rawLine.hasPrefix("---") {
                let current = oldLine
                lines.append(DiffLine(id: identifier, kind: .deletion, oldLine: current, newLine: nil, content: String(rawLine.dropFirst())))
                oldLine = increment(oldLine)
                continue
            }

            let content = rawLine.hasPrefix(" ") ? String(rawLine.dropFirst()) : rawLine
            lines.append(DiffLine(id: identifier, kind: .context, oldLine: oldLine, newLine: newLine, content: content))
            oldLine = increment(oldLine)
            newLine = increment(newLine)
        }

        if patch.isEmpty {
            lines = [
                DiffLine(
                    id: 0,
                    kind: .note,
                    oldLine: nil,
                    newLine: nil,
                    content: "No textual patch is available for this file. It may be binary, too large for the GitHub files API, or unchanged in textual form."
                )
            ]
        }

        return DiffFile(
            path: file.filename,
            previousPath: file.previousFilename,
            status: file.status,
            additions: file.additions,
            deletions: file.deletions,
            changes: file.changes,
            lines: lines
        )
    }

    private static func increment(_ value: Int?) -> Int? {
        value.map { $0 + 1 }
    }

    private static func parseHunkHeader(_ header: String) -> (oldStart: Int?, newStart: Int?) {
        let parts = header.split(separator: " ")
        guard parts.count >= 3 else {
            return (nil, nil)
        }

        let oldStart = parseLineStart(String(parts[1]), prefix: "-")
        let newStart = parseLineStart(String(parts[2]), prefix: "+")
        return (oldStart, newStart)
    }

    private static func parseLineStart(_ token: String, prefix: String) -> Int? {
        guard token.hasPrefix(prefix) else { return nil }
        let body = token.dropFirst()
        let start = body.split(separator: ",").first.map(String.init) ?? String(body)
        return Int(start)
    }
}

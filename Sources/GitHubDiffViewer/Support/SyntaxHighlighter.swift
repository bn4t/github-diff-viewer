import SwiftUI

enum SyntaxLanguage: String, Sendable {
    case swift
    case javascript
    case typescript
    case python
    case ruby
    case go
    case rust
    case json
    case markdown
    case shell
    case html
    case css
    case sql
    case plain

    init(path: String) {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        switch ext {
        case "swift":
            self = .swift
        case "js", "jsx", "mjs", "cjs":
            self = .javascript
        case "ts", "tsx":
            self = .typescript
        case "py":
            self = .python
        case "rb":
            self = .ruby
        case "go":
            self = .go
        case "rs":
            self = .rust
        case "json":
            self = .json
        case "md", "markdown":
            self = .markdown
        case "sh", "bash", "zsh":
            self = .shell
        case "html", "htm":
            self = .html
        case "css", "scss", "sass", "less":
            self = .css
        case "sql", "ddl", "dml":
            self = .sql
        default:
            self = .plain
        }
    }
}

enum SyntaxHighlighter {
    static func highlight(_ source: String, language: SyntaxLanguage, lineKind: DiffLineKind) -> AttributedString {
        // Account time spent highlighting on the main thread (the cost that
        // surfaces as scroll lag). Off-main background prep is not counted.
        let measureMain = Telem.enabled && Thread.isMainThread
        let started = measureMain ? DispatchTime.now().uptimeNanoseconds : 0
        defer {
            if measureMain {
                Telem.recordMain("highlight", nanos: DispatchTime.now().uptimeNanoseconds - started)
            }
        }

        guard !source.isEmpty else {
            return AttributedString(" ")
        }

        let palette = Palette(lineKind: lineKind)
        var result = AttributedString()

        for token in tokenize(source, language: language) {
            var fragment = AttributedString(token.text)
            fragment.foregroundColor = token.color(in: palette)
            result.append(fragment)
        }

        return result
    }

    private static func tokenize(_ source: String, language: SyntaxLanguage) -> [SyntaxToken] {
        if language == .plain {
            return [SyntaxToken(text: source, role: .plain)]
        }

        if language == .html {
            return tokenizeHTML(source)
        }

        var tokens: [SyntaxToken] = []
        var index = source.startIndex

        while index < source.endIndex {
            let character = source[index]

            if character == "\"" || character == "'" {
                let end = scanString(source, from: index, quote: character)
                tokens.append(SyntaxToken(text: String(source[index..<end]), role: .string))
                index = end
                continue
            }

            if startsLineComment(source, at: index, language: language) {
                tokens.append(SyntaxToken(text: String(source[index...]), role: .comment))
                break
            }

            if character.isNumber {
                let end = scanWhile(source, from: index) { $0.isNumber || $0 == "." || $0 == "_" }
                tokens.append(SyntaxToken(text: String(source[index..<end]), role: .number))
                index = end
                continue
            }

            if character.isIdentifierHead {
                let end = scanWhile(source, from: index) { $0.isIdentifierBody }
                let word = String(source[index..<end])
                tokens.append(SyntaxToken(text: word, role: role(for: word, in: source, after: end, language: language)))
                index = end
                continue
            }

            tokens.append(SyntaxToken(text: String(character), role: .plain))
            index = source.index(after: index)
        }

        return tokens
    }

    private static func scanString(_ source: String, from start: String.Index, quote: Character) -> String.Index {
        var index = source.index(after: start)
        var escaped = false

        while index < source.endIndex {
            let character = source[index]
            if character == quote && !escaped {
                return source.index(after: index)
            }

            escaped = character == "\\" && !escaped
            if character != "\\" {
                escaped = false
            }
            index = source.index(after: index)
        }

        return source.endIndex
    }

    private static func scanWhile(_ source: String, from start: String.Index, matches: (Character) -> Bool) -> String.Index {
        var index = start
        while index < source.endIndex, matches(source[index]) {
            index = source.index(after: index)
        }
        return index
    }

    private static func startsLineComment(_ source: String, at index: String.Index, language: SyntaxLanguage) -> Bool {
        let rest = source[index...]
        switch language {
        case .python, .ruby, .shell:
            return rest.hasPrefix("#")
        case .swift, .javascript, .typescript, .go, .rust, .json:
            return rest.hasPrefix("//")
        case .markdown, .html:
            return rest.hasPrefix("<!--")
        case .css:
            return rest.hasPrefix("//") || rest.hasPrefix("/*")
        case .sql:
            return rest.hasPrefix("--") || rest.hasPrefix("/*")
        case .plain:
            return false
        }
    }

    private static func keywords(for language: SyntaxLanguage) -> Set<String> {
        switch language {
        case .swift:
            ["actor", "as", "associatedtype", "async", "await", "case", "catch", "class", "defer", "else", "enum", "extension", "false", "final", "for", "func", "guard", "if", "import", "in", "init", "let", "nil", "private", "protocol", "public", "return", "self", "some", "static", "struct", "switch", "throw", "throws", "true", "try", "var", "where"]
        case .javascript, .typescript:
            ["async", "await", "break", "case", "catch", "class", "const", "default", "else", "export", "extends", "false", "finally", "for", "from", "function", "if", "import", "in", "interface", "let", "new", "null", "return", "switch", "throw", "true", "try", "type", "undefined", "var", "while"]
        case .python:
            ["and", "as", "async", "await", "class", "def", "elif", "else", "False", "for", "from", "if", "import", "in", "is", "lambda", "None", "not", "or", "pass", "raise", "return", "True", "try", "while", "with", "yield"]
        case .ruby:
            ["begin", "case", "class", "def", "do", "else", "elsif", "end", "false", "if", "module", "nil", "return", "self", "true", "unless", "while", "yield"]
        case .go:
            ["break", "case", "chan", "const", "continue", "defer", "else", "fallthrough", "for", "func", "go", "if", "import", "interface", "map", "package", "range", "return", "select", "struct", "switch", "type", "var"]
        case .rust:
            ["as", "async", "await", "break", "const", "crate", "else", "enum", "false", "fn", "for", "if", "impl", "in", "let", "loop", "match", "mod", "move", "mut", "pub", "ref", "return", "self", "static", "struct", "trait", "true", "type", "unsafe", "use", "where", "while"]
        case .json:
            ["true", "false", "null"]
        case .html:
            ["ng-template", "ng-container", "ng-content"]
        case .css, .markdown, .shell, .plain:
            []
        case .sql:
            [
                "ADD", "ALL", "ALTER", "AND", "ANY", "AS", "ASC", "BEGIN", "BETWEEN", "BY", "CASE", "CHECK",
                "COLUMN", "COMMIT", "CONSTRAINT", "CREATE", "CROSS", "DATABASE", "DEFAULT", "DELETE", "DESC",
                "DISTINCT", "DROP", "ELSE", "END", "EXCEPT", "EXISTS", "FALSE", "FOREIGN", "FROM", "FULL",
                "GROUP", "HAVING", "IF", "IN", "INDEX", "INNER", "INSERT", "INTERSECT", "INTO", "IS", "JOIN",
                "KEY", "LEFT", "LIKE", "LIMIT", "NOT", "NULL", "ON", "OR", "ORDER", "OUTER", "PRIMARY",
                "REFERENCES", "RETURNING", "RIGHT", "ROLLBACK", "SELECT", "SET", "TABLE", "THEN", "TRUE",
                "UNION", "UNIQUE", "UPDATE", "VALUES", "VIEW", "WHEN", "WHERE", "WITH"
            ]
        }
    }

    private static func tokenizeHTML(_ source: String) -> [SyntaxToken] {
        var tokens: [SyntaxToken] = []
        var index = source.startIndex

        while index < source.endIndex {
            if source[index...].hasPrefix("<!--") {
                let end = source[index...].range(of: "-->")?.upperBound ?? source.endIndex
                tokens.append(SyntaxToken(text: String(source[index..<end]), role: .comment))
                index = end
                continue
            }

            let character = source[index]
            if character == "<" {
                tokens.append(SyntaxToken(text: "<", role: .plain))
                index = source.index(after: index)

                if index < source.endIndex, source[index] == "/" {
                    tokens.append(SyntaxToken(text: "/", role: .plain))
                    index = source.index(after: index)
                }

                let tagEnd = scanWhile(source, from: index) { $0.isIdentifierBody || $0 == "-" }
                if tagEnd > index {
                    tokens.append(SyntaxToken(text: String(source[index..<tagEnd]), role: .type))
                    index = tagEnd
                }
                continue
            }

            if character == "\"" || character == "'" {
                let end = scanString(source, from: index, quote: character)
                tokens.append(SyntaxToken(text: String(source[index..<end]), role: .string))
                index = end
                continue
            }

            if character.isIdentifierHead || character == "*" || character == "#" || character == "[" || character == "(" {
                let end = scanWhile(source, from: index) {
                    $0.isIdentifierBody || $0 == "-" || $0 == "." || $0 == "*" || $0 == "#" || $0 == "[" || $0 == "]" || $0 == "(" || $0 == ")"
                }
                let text = String(source[index..<end])
                let role: SyntaxRole = text.hasPrefix("(") || text.hasPrefix("[") || text.hasPrefix("*") ? .function : .keyword
                tokens.append(SyntaxToken(text: text, role: role))
                index = end
                continue
            }

            tokens.append(SyntaxToken(text: String(character), role: .plain))
            index = source.index(after: index)
        }

        return tokens
    }

    private static func role(for word: String, in source: String, after end: String.Index, language: SyntaxLanguage) -> SyntaxRole {
        let lookupWord = language == .sql ? word.uppercased() : word

        if keywords(for: language).contains(lookupWord) {
            return .keyword
        }

        if types(for: language).contains(lookupWord) {
            return .type
        }

        if builtins(for: language).contains(lookupWord) {
            return .function
        }

        if nextNonWhitespace(in: source, after: end) == "(" {
            return .function
        }

        return .plain
    }

    private static func nextNonWhitespace(in source: String, after index: String.Index) -> Character? {
        var current = index
        while current < source.endIndex {
            let character = source[current]
            if !character.isWhitespace {
                return character
            }
            current = source.index(after: current)
        }
        return nil
    }

    private static func types(for language: SyntaxLanguage) -> Set<String> {
        switch language {
        case .go:
            ["any", "bool", "byte", "comparable", "complex64", "complex128", "error", "float32", "float64", "int", "int8", "int16", "int32", "int64", "rune", "string", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr"]
        case .swift:
            ["String", "Int", "Double", "Float", "Bool", "Array", "Dictionary", "Set", "Optional", "Result", "URL", "Data", "Date"]
        case .typescript, .javascript:
            ["Array", "Boolean", "Date", "Error", "EventEmitter", "HTMLElement", "Map", "NgModule", "Number", "Object", "Observable", "Promise", "Record", "Set", "Signal", "String", "TemplateRef", "WritableSignal", "unknown", "void"]
        case .sql:
            ["BIGINT", "BINARY", "BIT", "BOOLEAN", "CHAR", "DATE", "DATETIME", "DECIMAL", "DOUBLE", "FLOAT", "INT", "INTEGER", "INTERVAL", "JSON", "NUMERIC", "REAL", "SERIAL", "SMALLINT", "TEXT", "TIME", "TIMESTAMP", "UUID", "VARCHAR"]
        case .html, .css, .python, .ruby, .rust, .json, .markdown, .shell, .plain:
            []
        }
    }

    private static func builtins(for language: SyntaxLanguage) -> Set<String> {
        switch language {
        case .go:
            ["append", "cap", "clear", "close", "complex", "copy", "delete", "imag", "len", "make", "max", "min", "new", "panic", "print", "println", "real", "recover"]
        case .typescript:
            ["Component", "Directive", "HostBinding", "HostListener", "Injectable", "Input", "Output", "ViewChild", "ViewChildren", "computed", "effect", "inject", "signal"]
        case .sql:
            ["AVG", "COALESCE", "COUNT", "CURRENT_DATE", "CURRENT_TIME", "CURRENT_TIMESTAMP", "LOWER", "MAX", "MIN", "NOW", "SUM", "UPPER"]
        case .swift, .javascript, .html, .css, .python, .ruby, .rust, .json, .markdown, .shell, .plain:
            []
        }
    }
}

private struct SyntaxToken {
    let text: String
    let role: SyntaxRole

    func color(in palette: Palette) -> Color {
        switch role {
        case .keyword:
            palette.keyword
        case .string:
            palette.string
        case .number:
            palette.number
        case .comment:
            palette.comment
        case .function:
            palette.function
        case .type:
            palette.type
        case .plain:
            palette.plain
        }
    }
}

private enum SyntaxRole {
    case keyword
    case string
    case number
    case comment
    case function
    case type
    case plain
}

private struct Palette {
    let plain: Color
    let keyword: Color
    let string: Color
    let number: Color
    let comment: Color
    let function: Color
    let type: Color

    init(lineKind: DiffLineKind) {
        plain = Color(hex: 0xA9B7C6)
        keyword = Color(hex: 0xCC7832)
        string = Color(hex: 0x6A8759)
        number = Color(hex: 0x6897BB)
        comment = Color(hex: 0x808080)
        function = Color(hex: 0xFFC66D)
        type = Color(hex: 0xA9B7C6)
    }
}

private extension Character {
    var isIdentifierHead: Bool {
        isLetter || self == "_"
    }

    var isIdentifierBody: Bool {
        isIdentifierHead || isNumber
    }
}

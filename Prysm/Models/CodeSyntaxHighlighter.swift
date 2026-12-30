//
//  CodeSyntaxHighlighter.swift
//  Prysm
//
//  Zero-dependency lexical syntax highlighter modeled on AIElementsSwift's
//  AICodeTokenizer with Swift 6 strict concurrency and bounded caching.
//

import Foundation
import SwiftUI

/// Supported syntax highlighting languages for fenced code blocks.
nonisolated enum CodeLanguage: String, CaseIterable, Equatable, Hashable, Sendable {
    case swift
    case typescript
    case python
    case json
    case bash
    case go
    case rust
    case java
    case kotlin
    case c
    case cpp
    case csharp
    case ruby
    case php
    case sql
    case yaml
    case html
    case xml
    case css
    case plainText

    /// Resolves a Markdown fence info string (such as `"swift"`, `"tsx"`, or `"py title=app.py"`)
    /// to a supported language, falling back to `.plainText`.
    static func resolve(fenceInfo: String?) -> CodeLanguage {
        guard let fenceInfo else { return .plainText }
        let trimmed = fenceInfo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .plainText }
        let rawToken: Substring
        if let spaceIndex = trimmed.firstIndex(where: \.isWhitespace) {
            rawToken = trimmed[..<spaceIndex]
        } else {
            rawToken = trimmed[...]
        }
        let normalized = rawToken.lowercased()
        switch normalized {
        case "swift": return .swift
        case "ts", "tsx", "typescript", "js", "jsx", "javascript", "mjs", "cjs": return .typescript
        case "py", "python", "python3": return .python
        case "json", "jsonc", "json5": return .json
        case "sh", "bash", "zsh", "shell", "console": return .bash
        case "go", "golang": return .go
        case "rs", "rust": return .rust
        case "java": return .java
        case "kt", "kts", "kotlin": return .kotlin
        case "c", "h": return .c
        case "cpp", "c++", "cc", "cxx", "hpp", "hh", "hxx": return .cpp
        case "cs", "csharp", "c#": return .csharp
        case "rb", "ruby": return .ruby
        case "php": return .php
        case "sql", "sqlite", "postgres", "postgresql", "mysql": return .sql
        case "yml", "yaml": return .yaml
        case "html", "htm": return .html
        case "xml", "svg", "plist": return .xml
        case "css", "scss", "less": return .css
        default: return .plainText
        }
    }
}

/// Token classification produced by `CodeSyntaxHighlighter`.
nonisolated enum CodeTokenKind: Equatable, Hashable, Sendable {
    case plain
    case keyword
    case string
    case comment
    case number
}

/// A single lexical token emitted by `CodeSyntaxHighlighter.tokenize(_:language:)`.
nonisolated struct CodeToken: Equatable, Sendable {
    let kind: CodeTokenKind
    let text: String
}

private nonisolated final class HighlightedCodeBox: NSObject {
    let value: AttributedString
    init(_ value: AttributedString) { self.value = value }
}

private nonisolated final class SendableHighlightCache: @unchecked Sendable {
    let cache: NSCache<NSString, HighlightedCodeBox>

    init(countLimit: Int, totalCostLimit: Int) {
        let cache = NSCache<NSString, HighlightedCodeBox>()
        cache.countLimit = countLimit
        cache.totalCostLimit = totalCostLimit
        self.cache = cache
    }
}

/// Pure-Swift, zero-regex lexical highlighter with adaptive light/dark colors and bounded caching.
nonisolated enum CodeSyntaxHighlighter {
    private static let maxCachedBytes = 32_768
    private static let highlightCache = SendableHighlightCache(
        countLimit: 256,
        totalCostLimit: 4 * 1024 * 1024
    )

    /// Returns a syntax-highlighted `AttributedString` for `code` in `colorScheme`.
    static func highlight(
        _ code: String,
        fenceInfo: String?,
        colorScheme: ColorScheme
    ) -> AttributedString {
        highlight(code, language: CodeLanguage.resolve(fenceInfo: fenceInfo), colorScheme: colorScheme)
    }

    /// Returns a syntax-highlighted `AttributedString` for `code` and `language`.
    static func highlight(
        _ code: String,
        language: CodeLanguage,
        colorScheme: ColorScheme
    ) -> AttributedString {
        guard !code.isEmpty else { return AttributedString() }
        if language == .plainText {
            return AttributedString(code)
        }

        let byteCount = code.utf8.count
        let cacheKey: NSString?
        if byteCount <= maxCachedBytes {
            let schemeTag = colorScheme == .dark ? "d" : "l"
            let key = "\(schemeTag)|\(language.rawValue)|\(code)" as NSString
            if let cached = highlightCache.cache.object(forKey: key) {
                return cached.value
            }
            cacheKey = key
        } else {
            cacheKey = nil
        }

        let tokens = tokenize(code, language: language)
        var attributed = AttributedString()
        for token in tokens {
            var segment = AttributedString(token.text)
            if let color = color(for: token.kind, in: colorScheme) {
                segment[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = color
            }
            attributed.append(segment)
        }

        if let cacheKey {
            highlightCache.cache.setObject(HighlightedCodeBox(attributed), forKey: cacheKey, cost: byteCount)
        }
        return attributed
    }

    /// Tokenizes `code` into lossless lexical tokens for `language`.
    static func tokenize(_ code: String, language: CodeLanguage) -> [CodeToken] {
        guard !code.isEmpty else { return [] }
        let rules = rules(for: language)
        let characters = Array(code)
        var tokens: [CodeToken] = []
        var pendingPlain = ""
        var index = 0

        func flushPlain() {
            guard !pendingPlain.isEmpty else { return }
            tokens.append(CodeToken(kind: .plain, text: pendingPlain))
            pendingPlain.removeAll(keepingCapacity: true)
        }

        while index < characters.count {
            let character = characters[index]

            if let comment = matchComment(characters, at: index, rules: rules) {
                flushPlain()
                tokens.append(comment.token)
                index = comment.nextIndex
                continue
            }
            if let string = matchString(characters, at: index, rules: rules) {
                flushPlain()
                tokens.append(string.token)
                index = string.nextIndex
                continue
            }
            if character.isNumber, let number = matchNumber(characters, at: index) {
                flushPlain()
                tokens.append(number.token)
                index = number.nextIndex
                continue
            }
            if let tagName = matchTagName(characters, at: index, rules: rules) {
                flushPlain()
                tokens.append(tagName.token)
                index = tagName.nextIndex
                continue
            }
            if isIdentifierStart(character), let word = matchIdentifier(characters, at: index, rules: rules) {
                flushPlain()
                let isName = index > 0 && rules.namePrefixes.contains(characters[index - 1])
                let kind: CodeTokenKind = !isName && rules.isKeyword(word.token.text) ? .keyword : .plain
                tokens.append(CodeToken(kind: kind, text: word.token.text))
                index = word.nextIndex
                continue
            }
            pendingPlain.append(character)
            index += 1
        }
        flushPlain()
        return tokens
    }

    // MARK: - Adaptive Palette

    private static func color(for kind: CodeTokenKind, in colorScheme: ColorScheme) -> Color? {
        switch (kind, colorScheme) {
        case (.plain, _):
            return nil
        case (.keyword, .dark):
            return Color(red: 0.99, green: 0.42, blue: 0.64)
        case (.keyword, _):
            return Color(red: 0.61, green: 0.14, blue: 0.58)
        case (.string, .dark):
            return Color(red: 0.99, green: 0.51, blue: 0.44)
        case (.string, _):
            return Color(red: 0.77, green: 0.10, blue: 0.09)
        case (.comment, .dark):
            return Color(red: 0.52, green: 0.60, blue: 0.67)
        case (.comment, _):
            return Color(red: 0.36, green: 0.42, blue: 0.47)
        case (.number, .dark):
            return Color(red: 0.82, green: 0.75, blue: 0.41)
        case (.number, _):
            return Color(red: 0.11, green: 0.00, blue: 0.81)
        }
    }

    // MARK: - Scanning Helpers

    private static func matchComment(
        _ characters: [Character],
        at index: Int,
        rules: LanguageRules
    ) -> (token: CodeToken, nextIndex: Int)? {
        let isGluedToText = rules.containsProse && index > 0 && !characters[index - 1].isWhitespace
        for prefix in rules.lineCommentPrefixes where !isGluedToText && matches(characters, at: index, prefix) {
            var end = index
            while end < characters.count, characters[end] != "\n" { end += 1 }
            return (CodeToken(kind: .comment, text: String(characters[index..<end])), end)
        }
        for block in rules.blockComments where matches(characters, at: index, block.open) {
            var end = index + block.open.count
            while end < characters.count {
                if matches(characters, at: end, block.close) {
                    end += block.close.count
                    return (CodeToken(kind: .comment, text: String(characters[index..<end])), end)
                }
                end += 1
            }
            return (CodeToken(kind: .comment, text: String(characters[index...])), characters.count)
        }
        return nil
    }

    private static func matchString(
        _ characters: [Character],
        at index: Int,
        rules: LanguageRules
    ) -> (token: CodeToken, nextIndex: Int)? {
        let delimiter = characters[index]
        guard rules.stringDelimiters.contains(delimiter) else { return nil }
        if rules.containsProse, index > 0, isIdentifierPart(characters[index - 1]) { return nil }

        for triple in rules.tripleQuoteDelimiters where matches(characters, at: index, triple) {
            var end = index + triple.count
            while end < characters.count {
                if matches(characters, at: end, triple) {
                    end += triple.count
                    return (CodeToken(kind: .string, text: String(characters[index..<end])), end)
                }
                end += 1
            }
            return (CodeToken(kind: .string, text: String(characters[index...])), characters.count)
        }

        var end = index + 1
        while end < characters.count {
            let character = characters[end]
            if character == "\\", end + 1 < characters.count {
                end += 2
                continue
            }
            if character == delimiter {
                end += 1
                return (CodeToken(kind: .string, text: String(characters[index..<end])), end)
            }
            if character == "\n" { break }
            end += 1
        }
        return (CodeToken(kind: .string, text: String(characters[index..<min(end, characters.count)])), min(end, characters.count))
    }

    private static func matchNumber(_ characters: [Character], at index: Int) -> (token: CodeToken, nextIndex: Int)? {
        var end = index
        if characters[index] == "0", end + 1 < characters.count,
           characters[end + 1] == "x" || characters[end + 1] == "X" {
            end += 2
            while end < characters.count, characters[end].isHexDigit { end += 1 }
        } else {
            while end < characters.count, characters[end].isNumber { end += 1 }
            if end < characters.count, characters[end] == ".", end + 1 < characters.count,
               characters[end + 1].isNumber {
                end += 1
                while end < characters.count, characters[end].isNumber { end += 1 }
            }
            if end < characters.count, characters[end] == "e" || characters[end] == "E" {
                var probe = end + 1
                if probe < characters.count, characters[probe] == "+" || characters[probe] == "-" { probe += 1 }
                if probe < characters.count, characters[probe].isNumber {
                    end = probe
                    while end < characters.count, characters[end].isNumber { end += 1 }
                }
            }
        }
        guard end > index else { return nil }
        return (CodeToken(kind: .number, text: String(characters[index..<end])), end)
    }

    private static func matchIdentifier(
        _ characters: [Character],
        at index: Int,
        rules: LanguageRules
    ) -> (token: CodeToken, nextIndex: Int)? {
        var end = index
        while end < characters.count,
              isIdentifierPart(characters[end]) || rules.identifierJoiners.contains(characters[end]) {
            end += 1
        }
        return (CodeToken(kind: .plain, text: String(characters[index..<end])), end)
    }

    private static func matchTagName(
        _ characters: [Character],
        at index: Int,
        rules: LanguageRules
    ) -> (token: CodeToken, nextIndex: Int)? {
        guard rules.highlightsTagNames, index > 0, isIdentifierStart(characters[index]) else { return nil }
        var opener = index - 1
        if opener > 0 {
            let previous = characters[opener]
            if previous == "/" || previous == "!" || previous == "?" {
                opener -= 1
            }
        }
        guard characters[opener] == "<" else { return nil }
        var end = index
        while end < characters.count {
            let character = characters[end]
            if isIdentifierPart(character) || character == "-" || character == ":" || character == "." {
                end += 1
            } else {
                break
            }
        }
        return (CodeToken(kind: .keyword, text: String(characters[index..<end])), end)
    }

    private static func matches(_ characters: [Character], at index: Int, _ candidate: [Character]) -> Bool {
        guard index + candidate.count <= characters.count else { return false }
        for offset in 0..<candidate.count where characters[index + offset] != candidate[offset] {
            return false
        }
        return true
    }

    private static func isIdentifierStart(_ character: Character) -> Bool {
        character.isLetter || character == "_"
    }

    private static func isIdentifierPart(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    // MARK: - Static Sendable Language Rules

    private nonisolated struct BlockCommentDelimiter: Sendable {
        let open: [Character]
        let close: [Character]

        init(open: String, close: String) {
            self.open = Array(open)
            self.close = Array(close)
        }
    }

    private nonisolated struct LanguageRules: Sendable {
        let keywords: Set<String>
        let caseInsensitiveKeywords: Bool
        let lineCommentPrefixes: [[Character]]
        let blockComments: [BlockCommentDelimiter]
        let stringDelimiters: Set<Character>
        let tripleQuoteDelimiters: [[Character]]
        let highlightsTagNames: Bool
        let identifierJoiners: Set<Character>
        let namePrefixes: Set<Character>
        let containsProse: Bool

        init(
            keywords: Set<String> = [],
            caseInsensitiveKeywords: Bool = false,
            lineCommentPrefixes: [String] = [],
            blockComments: [BlockCommentDelimiter] = [],
            stringDelimiters: Set<Character> = ["\""],
            tripleQuoteDelimiters: [String] = [],
            highlightsTagNames: Bool = false,
            identifierJoiners: Set<Character> = [],
            namePrefixes: Set<Character> = [],
            containsProse: Bool = false
        ) {
            self.keywords = keywords
            self.caseInsensitiveKeywords = caseInsensitiveKeywords
            self.lineCommentPrefixes = lineCommentPrefixes.map(Array.init)
            self.blockComments = blockComments
            self.stringDelimiters = stringDelimiters
            self.tripleQuoteDelimiters = tripleQuoteDelimiters.map(Array.init)
            self.highlightsTagNames = highlightsTagNames
            self.identifierJoiners = identifierJoiners
            self.namePrefixes = namePrefixes
            self.containsProse = containsProse
        }

        func isKeyword(_ word: String) -> Bool {
            keywords.contains(caseInsensitiveKeywords ? word.lowercased() : word)
        }
    }

    private static let cStyleBlockComments: [BlockCommentDelimiter] = [
        BlockCommentDelimiter(open: "/*", close: "*/")
    ]

    private static let markupBlockComments: [BlockCommentDelimiter] = [
        BlockCommentDelimiter(open: "<!--", close: "-->")
    ]

    private static let cFamilyKeywords: Set<String> = [
        "auto", "bool", "break", "case", "char", "const", "continue", "default", "define", "do",
        "double", "elif", "else", "endif", "enum", "extern", "false", "float", "for", "goto", "if",
        "ifdef", "ifndef", "include", "inline", "int", "long", "pragma", "return", "short", "signed",
        "sizeof", "static", "struct", "switch", "true", "typedef", "undef", "union", "unsigned",
        "void", "volatile", "while"
    ]

    private static let swiftRules = LanguageRules(
        keywords: [
            "actor", "any", "as", "associatedtype", "async", "await", "break", "case", "catch",
            "class", "continue", "convenience", "default", "defer", "deinit", "didSet", "do",
            "else", "enum", "extension", "fallthrough", "false", "fileprivate", "final", "for",
            "func", "get", "guard", "if", "import", "in", "indirect", "init", "inout", "internal",
            "is", "lazy", "let", "mutating", "nil", "nonmutating", "open", "operator", "override",
            "private", "protocol", "public", "repeat", "required", "rethrows", "return", "self",
            "set", "some", "static", "struct", "subscript", "super", "switch", "throw", "throws",
            "true", "try", "typealias", "var", "weak", "where", "while", "willSet"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'", "`"],
        tripleQuoteDelimiters: ["\"\"\""]
    )

    private static let typescriptRules = LanguageRules(
        keywords: [
            "abstract", "any", "as", "async", "await", "break", "case", "catch", "class",
            "const", "continue", "declare", "default", "delete", "do", "else", "enum",
            "export", "extends", "false", "finally", "for", "from", "function", "if", "implements",
            "import", "in", "infer", "instanceof", "interface", "keyof", "let", "namespace",
            "new", "null", "of", "private", "protected", "public", "readonly", "return", "satisfies",
            "static", "super", "switch", "this", "throw", "true", "try", "type", "typeof", "var",
            "void", "while", "yield"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'", "`"]
    )

    private static let pythonRules = LanguageRules(
        keywords: [
            "and", "as", "assert", "async", "await", "break", "class", "continue", "def", "del",
            "elif", "else", "except", "False", "finally", "for", "from", "global", "if", "import",
            "in", "is", "lambda", "None", "nonlocal", "not", "or", "pass", "raise", "return",
            "True", "try", "while", "with", "yield"
        ],
        lineCommentPrefixes: ["#"],
        stringDelimiters: ["\"", "'"],
        tripleQuoteDelimiters: ["\"\"\"", "'''"]
    )

    private static let jsonRules = LanguageRules(
        keywords: ["true", "false", "null"],
        lineCommentPrefixes: [],
        stringDelimiters: ["\""]
    )

    private static let bashRules = LanguageRules(
        keywords: [
            "alias", "case", "declare", "do", "done", "elif", "else", "esac", "exit", "export",
            "fi", "for", "function", "if", "in", "local", "return", "select", "set", "shift",
            "source", "then", "trap", "unset", "until", "while"
        ],
        lineCommentPrefixes: ["#"],
        stringDelimiters: ["\"", "'"]
    )

    private static let goRules = LanguageRules(
        keywords: [
            "break", "case", "chan", "const", "continue", "default", "defer", "else", "fallthrough",
            "false", "for", "func", "go", "goto", "if", "import", "interface", "map", "nil",
            "package", "range", "return", "select", "struct", "switch", "true", "type", "var"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "`"]
    )

    private static let rustRules = LanguageRules(
        keywords: [
            "as", "async", "await", "break", "const", "continue", "crate", "dyn", "else", "enum",
            "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop", "match", "mod",
            "move", "mut", "pub", "ref", "return", "self", "Self", "static", "struct", "super",
            "trait", "true", "type", "union", "unsafe", "use", "where", "while"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\""]
    )

    private static let javaRules = LanguageRules(
        keywords: [
            "abstract", "assert", "boolean", "break", "byte", "case", "catch", "char", "class",
            "continue", "default", "do", "double", "else", "enum", "extends", "false", "final",
            "finally", "float", "for", "if", "implements", "import", "instanceof", "int",
            "interface", "long", "native", "new", "null", "package", "permits", "private",
            "protected", "public", "record", "return", "sealed", "short", "static", "super",
            "switch", "synchronized", "this", "throw", "throws", "transient", "true", "try", "var",
            "void", "volatile", "while", "yield"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"],
        tripleQuoteDelimiters: ["\"\"\""]
    )

    private static let kotlinRules = LanguageRules(
        keywords: [
            "abstract", "as", "break", "by", "catch", "class", "companion", "const", "constructor",
            "continue", "data", "do", "else", "enum", "false", "final", "finally", "for", "fun",
            "if", "import", "in", "init", "inline", "interface", "internal", "is", "lateinit",
            "null", "object", "open", "operator", "out", "override", "package", "private",
            "protected", "public", "return", "sealed", "super", "suspend", "this", "throw", "true",
            "try", "typealias", "val", "var", "vararg", "when", "where", "while"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"],
        tripleQuoteDelimiters: ["\"\"\""]
    )

    private static let cRules = LanguageRules(
        keywords: cFamilyKeywords.union(["NULL", "register", "restrict"]),
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"]
    )

    private static let cppRules = LanguageRules(
        keywords: cFamilyKeywords.union([
            "catch", "class", "co_await", "co_return", "co_yield", "concept", "consteval",
            "constexpr", "constinit", "const_cast", "decltype", "delete", "dynamic_cast",
            "explicit", "final", "friend", "mutable", "namespace", "new", "noexcept", "nullptr",
            "operator", "override", "private", "protected", "public", "reinterpret_cast",
            "requires", "static_assert", "static_cast", "template", "this", "throw", "try",
            "typeid", "typename", "using", "virtual"
        ]),
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"]
    )

    private static let csharpRules = LanguageRules(
        keywords: [
            "abstract", "as", "async", "await", "base", "bool", "break", "byte", "case", "catch",
            "char", "checked", "class", "const", "continue", "decimal", "default", "delegate", "do",
            "double", "else", "enum", "event", "explicit", "extern", "false", "finally", "fixed",
            "float", "for", "foreach", "get", "if", "implicit", "in", "init", "int", "interface",
            "internal", "is", "lock", "long", "namespace", "new", "null", "object", "operator",
            "out", "override", "params", "private", "protected", "public", "readonly", "record",
            "ref", "return", "sealed", "set", "short", "sizeof", "static", "string", "struct",
            "switch", "this", "throw", "true", "try", "typeof", "uint", "ulong", "unsafe", "using",
            "var", "virtual", "void", "volatile", "when", "where", "while", "yield"
        ],
        lineCommentPrefixes: ["//"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"],
        tripleQuoteDelimiters: ["\"\"\""]
    )

    private static let rubyRules = LanguageRules(
        keywords: [
            "alias", "and", "begin", "break", "case", "class", "def", "defined", "do", "else",
            "elsif", "end", "ensure", "extend", "false", "for", "if", "in", "include", "module",
            "next", "nil", "not", "or", "private", "protected", "public", "raise", "redo",
            "require", "require_relative", "rescue", "retry", "return", "self", "super", "then",
            "true", "undef", "unless", "until", "when", "while", "yield"
        ],
        lineCommentPrefixes: ["#"],
        stringDelimiters: ["\"", "'", "`"]
    )

    private static let phpRules = LanguageRules(
        keywords: [
            "abstract", "array", "as", "break", "callable", "case", "catch", "class", "clone",
            "const", "continue", "declare", "default", "do", "echo", "else", "elseif", "enum",
            "extends", "false", "FALSE", "final", "finally", "fn", "for", "foreach", "function",
            "global", "if", "implements", "include", "include_once", "instanceof", "insteadof",
            "interface", "isset", "match", "namespace", "new", "null", "NULL", "print", "private",
            "protected", "public", "readonly", "require", "require_once", "return", "static",
            "switch", "throw", "trait", "true", "TRUE", "try", "unset", "use", "var", "while",
            "yield"
        ],
        lineCommentPrefixes: ["//", "# ", "#!"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'", "`"],
        namePrefixes: ["$"]
    )

    private static let sqlRules = LanguageRules(
        keywords: [
            "add", "all", "alter", "and", "as", "asc", "begin", "between", "by", "cascade", "case",
            "check", "commit", "constraint", "create", "cross", "database", "default", "delete",
            "desc", "distinct", "drop", "else", "end", "except", "exists", "false", "foreign",
            "from", "full", "function", "grant", "group", "having", "if", "in", "index", "inner",
            "insert", "intersect", "into", "is", "join", "key", "left", "like", "limit", "not",
            "null", "offset", "on", "or", "order", "outer", "over", "partition", "primary",
            "procedure", "recursive", "references", "replace", "returning", "revoke", "right",
            "rollback", "select", "set", "table", "then", "transaction", "trigger", "true",
            "truncate", "union", "unique", "update", "using", "values", "view", "when", "where",
            "with"
        ],
        caseInsensitiveKeywords: true,
        lineCommentPrefixes: ["--"],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'", "`"]
    )

    private static let yamlRules = LanguageRules(
        keywords: ["true", "false", "null"],
        caseInsensitiveKeywords: true,
        lineCommentPrefixes: ["#"],
        stringDelimiters: ["\"", "'"],
        containsProse: true
    )

    private static let markupRules = LanguageRules(
        blockComments: markupBlockComments,
        stringDelimiters: ["\"", "'"],
        highlightsTagNames: true,
        containsProse: true
    )

    private static let cssRules = LanguageRules(
        keywords: [
            "and", "auto", "calc", "charset", "each", "else", "extend", "for", "forward", "from",
            "function", "if", "import", "important", "include", "inherit", "initial", "keyframes",
            "media", "mixin", "none", "not", "only", "or", "return", "revert", "supports", "to",
            "unset", "use", "var", "while"
        ],
        blockComments: cStyleBlockComments,
        stringDelimiters: ["\"", "'"],
        identifierJoiners: ["-"],
        namePrefixes: ["-", "$", ".", "#"],
        containsProse: true
    )

    private static let plainTextRules = LanguageRules(
        keywords: [],
        lineCommentPrefixes: [],
        stringDelimiters: []
    )

    private static func rules(for language: CodeLanguage) -> LanguageRules {
        switch language {
        case .swift: swiftRules
        case .typescript: typescriptRules
        case .python: pythonRules
        case .json: jsonRules
        case .bash: bashRules
        case .go: goRules
        case .rust: rustRules
        case .java: javaRules
        case .kotlin: kotlinRules
        case .c: cRules
        case .cpp: cppRules
        case .csharp: csharpRules
        case .ruby: rubyRules
        case .php: phpRules
        case .sql: sqlRules
        case .yaml: yamlRules
        case .html, .xml: markupRules
        case .css: cssRules
        case .plainText: plainTextRules
        }
    }
}

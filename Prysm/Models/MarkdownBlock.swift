//
//  MarkdownBlock.swift
//  Prysm
//

import Foundation

/// A part of a message that is laid out on its own.
enum MarkdownBlock: Equatable {
    /// Text whose inline formatting has not been read yet. Tables stay as typed.
    case text(String)
    case heading(level: Int, text: String)
    /// `level` is 0 for the outermost list.
    case listItem(level: Int, marker: String, text: String)
    case codeBlock(language: String?, code: String)
}

enum MarkdownRenderer {
    /// Splits a message into blocks. A code fence that is still open, as it is
    /// while an answer arrives, runs to the end.
    static func parseBlocks(from content: String) -> [MarkdownBlock] {
        let lines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var textLines: [String] = []
        var codeLines: [String]?
        var codeLanguage: String?
        /// Indentation of each list that the current line may belong to.
        var listIndents: [Int] = []

        func endText() {
            let isBlank = { (line: String) in line.allSatisfy(\.isWhitespace) }
            // The layout puts space between blocks, so blank lines there would double it
            let text = textLines.drop(while: isBlank).reversed().drop(while: isBlank).reversed()
            if !text.isEmpty {
                blocks.append(.text(text.joined(separator: "\n")))
            }
            textLines = []
        }

        func endCode() {
            guard let lines = codeLines else { return }
            blocks.append(.codeBlock(language: codeLanguage, code: lines.joined(separator: "\n")))
            codeLines = nil
            codeLanguage = nil
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if codeLines != nil {
                    endCode()
                } else {
                    endText()
                    let language = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
                    codeLanguage = language.isEmpty ? nil : language
                    codeLines = []
                }
            } else if codeLines != nil {
                codeLines?.append(line)
            } else if let (level, text) = heading(in: trimmed) {
                endText()
                listIndents = []
                blocks.append(.heading(level: level, text: text))
            } else if let (marker, text) = listItem(in: trimmed) {
                endText()
                let indent = indentation(of: line)
                while let last = listIndents.last, last > indent {
                    listIndents.removeLast()
                }
                if listIndents.last != indent {
                    listIndents.append(indent)
                }
                blocks.append(.listItem(level: listIndents.count - 1, marker: marker, text: text))
            } else if !trimmed.isEmpty, indentation(of: line) >= 2, textLines.isEmpty,
                      case .listItem(let level, let marker, let text) = blocks.last {
                // An indented line goes on with the item above it
                blocks[blocks.count - 1] = .listItem(level: level, marker: marker, text: text + "\n" + trimmed)
            } else {
                if !trimmed.isEmpty {
                    listIndents = []
                }
                textLines.append(line)
            }
        }
        endCode()
        endText()
        return blocks
    }

    private static func heading(in line: String) -> (level: Int, text: String)? {
        let level = line.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first?.isWhitespace == true else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (level, text)
    }

    private static func listItem(in line: String) -> (marker: String, text: String)? {
        let marker: String
        let rest: Substring
        if let first = line.first, "-*+".contains(first) {
            marker = "•"
            rest = line.dropFirst()
        } else {
            let digits = line.prefix { $0.isASCII && $0.isNumber }
            let afterDigits = line.dropFirst(digits.count)
            guard (1...9).contains(digits.count), let end = afterDigits.first, ".)".contains(end) else { return nil }
            marker = "\(digits)\(end)"
            rest = afterDigits.dropFirst()
        }
        guard rest.first?.isWhitespace == true else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        // Lines such as "- - -" are dividers
        guard text.contains(where: { !"-*+ ".contains($0) }) else { return nil }
        return (marker, text)
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }
}

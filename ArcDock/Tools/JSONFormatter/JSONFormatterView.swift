import AppKit
import SwiftUI

struct JSONFormatterView: View {
    let context: ToolContext

    @AppStorage(LanguageSettings.key) private var language = LanguageSettings.current.rawValue
    @State private var input = ""
    @State private var output = ""
    @State private var error: String?
    @State private var indentation = 2
    @State private var copied = false

    var body: some View {
        let _ = language
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("JSON Formatter"), systemImage: "curlybraces").font(.headline)
                Spacer()
                Button(L10n.tr("Close"), systemImage: "xmark", action: context.close).labelStyle(.iconOnly)
            }

            HStack {
                Picker(L10n.tr("Indentation"), selection: $indentation) {
                    Text(L10n.tr("2 Spaces")).tag(2)
                    Text(L10n.tr("4 Spaces")).tag(4)
                    Text(L10n.tr("Tab")).tag(-1)
                }
                .frame(width: 170)
                Button(L10n.tr("Format"), systemImage: "text.alignleft") { format(minified: false) }
                Button(L10n.tr("Minify"), systemImage: "arrow.left.and.right") { format(minified: true) }
                Spacer()
                Button(L10n.tr("Clear"), systemImage: "trash") {
                    input = ""
                    output = ""
                    error = nil
                    copied = false
                }
            }

            Text(L10n.tr("Input")).font(.subheadline.weight(.medium))
            TextEditor(text: $input)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                .frame(minHeight: 80)
                .onChange(of: input) { _, _ in error = nil; copied = false }

            HStack {
                Text(L10n.tr("Output")).font(.subheadline.weight(.medium))
                Spacer()
                if let error {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Button(copied ? L10n.tr("Copied") : L10n.tr("Copy Result"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(output, forType: .string)
                    copied = true
                }
                .disabled(output.isEmpty)
            }
            ScrollView {
                Text(output)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, minHeight: 45, alignment: .topLeading)
                    .padding(8)
            }
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            .frame(minHeight: 55)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(12)
    }

    private func format(minified: Bool) {
        let source = input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        do {
            var formatter = JSONLexicalFormatter(source, indentation: indentation, minified: minified)
            output = try formatter.format()
            error = nil
            copied = false
        } catch {
            output = ""
            let index = (error as? JSONLexicalFormatter.FormatError)?.index ?? 0
            let prefix = source.prefix(index)
            let line = prefix.filter { $0 == "\n" }.count + 1
            let column = (prefix.split(separator: "\n", omittingEmptySubsequences: false).last?.count ?? 0) + 1
            self.error = L10n.format("Invalid JSON at line %d, column %d.", line, column)
            copied = false
        }
    }
}

private struct JSONLexicalFormatter {
    private let characters: [Character]
    private let indentation: String
    private let minified: Bool
    private var index = 0

    init(_ input: String, indentation: Int, minified: Bool) {
        characters = Array(input)
        self.indentation = indentation == -1 ? "\t" : String(repeating: " ", count: indentation)
        self.minified = minified
    }

    mutating func format() throws -> String {
        skipWhitespace()
        let result = try value(depth: 0)
        skipWhitespace()
        guard index == characters.count else { throw FormatError(index: index) }
        return result
    }

    private mutating func value(depth: Int) throws -> String {
        guard index < characters.count else { throw FormatError(index: index) }
        switch characters[index] {
        case "[": return try container(open: "[", close: "]", depth: depth, isObject: false)
        case "{": return try container(open: "{", close: "}", depth: depth, isObject: true)
        case "\"": return try stringToken()
        default:
            let start = index
            while index < characters.count,
                  characters[index] != ",",
                  characters[index] != "]",
                  characters[index] != "}",
                  !Self.isWhitespace(characters[index]) {
                index += 1
            }
            guard index > start else { throw FormatError(index: index) }
            let token = String(characters[start..<index])
            guard token == "true" || token == "false" || token == "null" || Self.isNumber(characters, in: start..<index) else {
                throw FormatError(index: start)
            }
            return token
        }
    }

    private mutating func container(open: Character, close: Character, depth: Int, isObject: Bool) throws -> String {
        index += 1
        skipWhitespace()
        if index < characters.count && characters[index] == close {
            index += 1
            return "\(open)\(close)"
        }

        var parts: [String] = []
        var closed = false
        while index < characters.count {
            skipWhitespace()
            if isObject {
                guard index < characters.count, characters[index] == "\"" else { throw FormatError(index: index) }
                let key = try stringToken()
                skipWhitespace()
                guard index < characters.count, characters[index] == ":" else { throw FormatError(index: index) }
                index += 1
                skipWhitespace()
                parts.append("\(key)\(minified ? ":" : ": ")\(try value(depth: depth + 1))")
            } else {
                parts.append(try value(depth: depth + 1))
            }
            skipWhitespace()
            guard index < characters.count else { throw FormatError(index: index) }
            if characters[index] == close {
                index += 1
                closed = true
                break
            }
            guard characters[index] == "," else { throw FormatError(index: index) }
            index += 1
        }
        guard closed else { throw FormatError(index: index) }

        if minified { return "\(open)\(parts.joined(separator: ","))\(close)" }
        let childIndent = String(repeating: indentation, count: depth + 1)
        let currentIndent = String(repeating: indentation, count: depth)
        return "\(open)\n\(childIndent)\(parts.joined(separator: ",\n\(childIndent)"))\n\(currentIndent)\(close)"
    }

    private mutating func stringToken() throws -> String {
        let start = index
        index += 1
        while index < characters.count {
            let character = characters[index]
            if character == "\"" {
                index += 1
                return String(characters[start..<index])
            } else if character == "\\" {
                index += 1
                guard index < characters.count else { throw FormatError(index: index) }
                let escape = characters[index]
                if escape == "u" {
                    guard index + 4 < characters.count,
                          characters[(index + 1)...(index + 4)].allSatisfy({ $0.isHexDigit }) else {
                        throw FormatError(index: index)
                    }
                    index += 5
                } else {
                    guard "\"\\/bfnrt".contains(escape) else { throw FormatError(index: index) }
                    index += 1
                }
            } else if character.unicodeScalars.contains(where: { $0.value < 0x20 }) {
                throw FormatError(index: index)
            } else {
                index += 1
            }
        }
        throw FormatError(index: start)
    }

    private mutating func skipWhitespace() {
        while index < characters.count && Self.isWhitespace(characters[index]) { index += 1 }
    }

    private static func isWhitespace(_ character: Character) -> Bool {
        character == " " || character == "\t" || character == "\r" || character == "\n"
    }

    private static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character)
    }

    private static func isNumber(_ characters: [Character], in range: Range<Int>) -> Bool {
        var index = range.lowerBound
        let endIndex = range.upperBound
        if index < endIndex && characters[index] == "-" { index += 1 }
        guard index < endIndex else { return false }
        if characters[index] == "0" {
            index += 1
            if index < endIndex && Self.isDigit(characters[index]) { return false }
        } else {
            guard ("1"..."9").contains(characters[index]) else { return false }
            while index < endIndex && Self.isDigit(characters[index]) { index += 1 }
        }
        if index < endIndex && characters[index] == "." {
            index += 1
            let start = index
            while index < endIndex && Self.isDigit(characters[index]) { index += 1 }
            guard index > start else { return false }
        }
        if index < endIndex && (characters[index] == "e" || characters[index] == "E") {
            index += 1
            if index < endIndex && (characters[index] == "+" || characters[index] == "-") { index += 1 }
            let start = index
            while index < endIndex && Self.isDigit(characters[index]) { index += 1 }
            guard index > start else { return false }
        }
        return index == endIndex
    }

    struct FormatError: Error {
        let index: Int
    }
}

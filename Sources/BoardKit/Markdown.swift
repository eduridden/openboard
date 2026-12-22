import Foundation

/// The block structure of Markdown notes: what is a heading, a list, a table, and so on. Text inside a block keeps its
/// own marks (`**bold**`, links), which the view leaves to Foundation.
public enum Markdown {
    public enum Block: Equatable, Sendable {
        case heading(level: Int, text: String)
        case paragraph(String)
        case item(ListItem)
        case quote([Block])
        case code(String, indent: Int)
        case table(Table)
        case rule
    }

    public struct ListItem: Equatable, Sendable {
        public enum Marker: Equatable, Sendable {
            case bullet, number(Int)
            /// `line` is where it is in the notes, to check it off there.
            case task(isDone: Bool, line: Int)
        }

        public var marker: Marker
        /// How deep it is nested, from 0.
        public var level: Int
        public var text: String
    }

    public struct Table: Equatable, Sendable {
        public enum Alignment: Sendable { case leading, center, trailing }

        public var header: [String]
        public var alignments: [Alignment]
        /// Every row has as many cells as the header.
        public var rows: [[String]]
    }

    public static func blocks(_ text: String) -> [Block] {
        blocks(text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init), firstLine: 0, depth: 0)
    }

    /// The notes with the task on that line checked or unchecked. They come back as they were if the line no longer says
    /// `text`, because someone edited them in the meantime.
    public static func togglingTask(line: Int, text: String, in notes: String) -> String {
        var lines = notes.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        guard lines.indices.contains(line), text.isEmpty || lines[line].contains(text.prefix { !$0.isNewline }),
              let box = lines[line].firstMatch(of: /\[([ xX])\]/) else { return notes }
        lines[line].replaceSubrange(box.range, with: box.1 == " " ? "[x]" : "[ ]")
        return lines.joined(separator: "\n")
    }

    // MARK: Reading

    private static func blocks(_ lines: [String], firstLine: Int, depth: Int) -> [Block] {
        var result: [Block] = []
        /// How far each open list level is indented, outermost first.
        var levels: [Int] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.allSatisfy(\.isWhitespace) {
                index += 1
            } else if let mark = fenceMark(line) {
                let indent = indentation(line)
                var code: [String] = []
                index += 1
                while index < lines.count, !isFenceEnd(lines[index], mark) {
                    code.append(String(lines[index].dropFirst(min(indent, indentation(lines[index])))))
                    index += 1
                }
                index += 1
                result.append(.code(code.joined(separator: "\n"), indent: indent == 0 ? 0 : levels.count))
            } else if let (level, rest) = headingStart(line) {
                result.append(.heading(level: level, text: headingText(rest)))
                (levels, index) = ([], index + 1)
            } else if isRule(line) {
                result.append(.rule)
                (levels, index) = ([], index + 1)
            } else if isQuote(line) {
                let start = index
                var inner: [String] = []
                while index < lines.count, isQuote(lines[index]) {
                    inner.append(lines[index].replacing(/^\s*> ?/, with: ""))
                    index += 1
                }
                // Far deeper than anyone quotes, and it keeps a line of a thousand > from using up the stack.
                result.append(depth < 8 ? .quote(blocks(inner, firstLine: firstLine + start, depth: depth + 1))
                    : .paragraph(inner.joined(separator: "\n")))
                levels = []
            } else if let (marker, start) = listMarker(line, at: firstLine + index) {
                let indent = indentation(line)
                while let last = levels.last, last > indent { levels.removeLast() }
                if levels.last.map({ indent > $0 + 1 }) ?? true { levels.append(indent) }
                var text = [start]
                index += 1
                while index < lines.count, !startsBlock(lines, index) {
                    text.append(lines[index].trimmed)
                    index += 1
                }
                result.append(.item(ListItem(marker: marker, level: levels.count - 1, text: text.joined(separator: "\n"))))
            } else if let table = table(lines, &index) {
                result.append(.table(table))
                levels = []
            } else {
                // A paragraph, or one that a line of = or - under it makes a heading. Line breaks are kept as typed.
                if indentation(line) == 0 { levels = [] }
                var text = [line.trimmed]
                index += 1
                var level: Int?
                while index < lines.count {
                    if lines[index].contains(/^ {0,3}=+\s*$/) { level = 1 } else if lines[index].contains(/^ {0,3}-{2,}\s*$/) { level = 2 }
                    if level != nil { index += 1; break }
                    if startsBlock(lines, index) { break }
                    text.append(lines[index].trimmed)
                    index += 1
                }
                let joined = text.joined(separator: "\n")
                result.append(level.map { .heading(level: $0, text: joined) } ?? .paragraph(joined))
            }
        }
        return result
    }

    /// Whether the line ends the paragraph or list item before it.
    private static func startsBlock(_ lines: [String], _ index: Int) -> Bool {
        let line = lines[index]
        return line.allSatisfy(\.isWhitespace) || fenceMark(line) != nil || headingStart(line) != nil
            || isRule(line) || isQuote(line) || listMarker(line, at: 0) != nil || isTableStart(lines, index)
    }

    // A pattern matches only the start of a line. One that reads on to the end can take minutes on a long line.

    /// The run of ` or ~ that opens a code block. No ` may follow it.
    private static func fenceMark(_ line: String) -> String? {
        guard let found = line.prefixMatch(of: /\s*(`{3,}|~{3,})/),
              !line[found.range.upperBound...].contains(where: { $0 == "`" }) else { return nil }
        return String(found.1)
    }

    /// The level of a `#` heading, and what follows the marks.
    private static func headingStart(_ line: String) -> (level: Int, rest: Substring)? {
        guard let found = line.prefixMatch(of: /^ {0,3}(#{1,6})/) else { return nil }
        let rest = line[found.range.upperBound...]
        return rest.first?.isWhitespace ?? true ? (found.1.count, rest) : nil
    }

    /// The text of a heading, without the space around it or a closing run of `#`.
    private static func headingText(_ rest: Substring) -> String {
        let text = dropping(rest.drop(while: \.isWhitespace), fromEndWhile: \.isWhitespace)
        let open = dropping(text, fromEndWhile: { $0 == "#" })
        // The run closes the heading only after a space. `C#` keeps its mark, and so does a text that is all `#`.
        return String(open.last?.isWhitespace == true ? dropping(open, fromEndWhile: \.isWhitespace) : text)
    }

    private static func dropping(_ text: Substring, fromEndWhile matches: (Character) -> Bool) -> Substring {
        text[..<(text.lastIndex { !matches($0) }.map { text.index(after: $0) } ?? text.startIndex)]
    }

    private static func isRule(_ line: String) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        return marks.count >= 3 && "-*_".contains(marks.first!) && marks.allSatisfy { $0 == marks.first }
    }

    private static func isQuote(_ line: String) -> Bool { line.contains(/^ {0,3}>/) }

    private static func isFenceEnd(_ line: String, _ mark: String) -> Bool {
        let text = line.trimmed
        return text.count >= mark.count && text.allSatisfy { $0 == mark.first }
    }

    /// Spaces before the text; a tab goes to the next multiple of four.
    private static func indentation(_ line: String) -> Int {
        var width = 0
        for character in line {
            if character == " " { width += 1 } else if character == "\t" { width += 4 - width % 4 } else { break }
        }
        return width
    }

    private static func listMarker(_ line: String, at number: Int) -> (ListItem.Marker, String)? {
        guard let found = line.firstMatch(of: /^\s*(?:[-*+]|(\d{1,9})[.)])(?:\s+(.*))?$/) else { return nil }
        let text = String(found.2 ?? "").trimmed
        if let box = text.firstMatch(of: /^\[([ xX])\](?:\s+(.*))?$/) {
            return (.task(isDone: box.1 != " ", line: number), String(box.2 ?? ""))
        }
        return (found.1.flatMap { Int($0) }.map { .number($0) } ?? .bullet, text)
    }

    // MARK: Tables

    private static func isTableStart(_ lines: [String], _ index: Int) -> Bool {
        guard index + 1 < lines.count, lines[index].contains("|"), let alignments = alignments(lines[index + 1]) else { return false }
        return cells(lines[index]).count == alignments.count
    }

    private static func table(_ lines: [String], _ index: inout Int) -> Table? {
        guard isTableStart(lines, index), let alignments = alignments(lines[index + 1]) else { return nil }
        var table = Table(header: cells(lines[index]), alignments: alignments, rows: [])
        index += 2
        while index < lines.count, lines[index].contains("|") {
            let row = cells(lines[index])
            table.rows.append((0..<alignments.count).map { row.indices.contains($0) ? row[$0] : "" })
            index += 1
        }
        return table
    }

    private static func alignments(_ line: String) -> [Table.Alignment]? {
        guard line.contains("|"), line.contains("-") else { return nil }
        let cells = cells(line)
        guard cells.allSatisfy({ $0.contains(/^:?-+:?$/) }) else { return nil }
        return cells.map { $0.hasSuffix(":") ? ($0.hasPrefix(":") ? .center : .trailing) : .leading }
    }

    /// Splits at `|`, except `\|` and the ones inside `code`.
    private static func cells(_ line: String) -> [String] {
        var cells = [""], isCode = false, isEscaped = false
        for character in line.trimmed {
            if isEscaped {
                cells[cells.count - 1] += character == "|" ? "|" : "\\\(character)"
                isEscaped = false
            } else if character == "\\" {
                isEscaped = true
            } else if character == "|", !isCode {
                cells.append("")
            } else {
                if character == "`" { isCode.toggle() }
                cells[cells.count - 1].append(character)
            }
        }
        if isEscaped { cells[cells.count - 1] += "\\" }
        cells = cells.map(\.trimmed)
        if cells.count > 1, cells.first == "" { cells.removeFirst() }
        if cells.count > 1, cells.last == "" { cells.removeLast() }
        return cells
    }
}

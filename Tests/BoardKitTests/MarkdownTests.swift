@testable import BoardKit
import Testing

private typealias Item = Markdown.ListItem

@Suite struct MarkdownBlocks {
    @Test func headingsParagraphsAndRules() {
        #expect(Markdown.blocks("# Plan #\ntext **bold**\nsame block\n\n---\n#hashtag\n\nTitle\n===\nSmaller\n--") == [
            .heading(level: 1, text: "Plan"), .paragraph("text **bold**\nsame block"), .rule, .paragraph("#hashtag"),
            .heading(level: 1, text: "Title"), .heading(level: 2, text: "Smaller"),
        ])
        #expect(Markdown.blocks("") == [] && Markdown.blocks("\n  \n") == [])
    }

    @Test func listsNestAndWrap() {
        #expect(Markdown.blocks("- a\n  more\n  - b\n    1. c\n- d\n* [ ] e\n- [x] f\n3) g") == [
            .item(Item(marker: .bullet, level: 0, text: "a\nmore")), .item(Item(marker: .bullet, level: 1, text: "b")),
            .item(Item(marker: .number(1), level: 2, text: "c")), .item(Item(marker: .bullet, level: 0, text: "d")),
            .item(Item(marker: .task(isDone: false, line: 5), level: 0, text: "e")),
            .item(Item(marker: .task(isDone: true, line: 6), level: 0, text: "f")),
            .item(Item(marker: .number(3), level: 0, text: "g")),
        ])
        #expect(Markdown.blocks("-no\n1.5 metres\n*emphasis* here") == [.paragraph("-no\n1.5 metres\n*emphasis* here")])
    }

    @Test func codeKeepsItsText() {
        #expect(Markdown.blocks("```swift\nlet a = 1\n\n  # not a heading\n```\nafter") == [
            .code("let a = 1\n\n  # not a heading", indent: 0), .paragraph("after"),
        ])
        #expect(Markdown.blocks("- a\n  ```\n  x\n    y\n  ```") == [
            .item(Item(marker: .bullet, level: 0, text: "a")), .code("x\n  y", indent: 1),
        ])
        #expect(Markdown.blocks("~~~\nnever closed") == [.code("never closed", indent: 0)])
    }

    @Test func tables() {
        #expect(Markdown.blocks("Before\n| A | B | C |\n|:--|:-:|--:|\n| 1 | `x|y` |\n| a \\| b | 2 | 3 | 4 |\n\nAfter") == [
            .paragraph("Before"),
            .table(Markdown.Table(header: ["A", "B", "C"], alignments: [.leading, .center, .trailing],
                                  rows: [["1", "`x|y`", ""], ["a | b", "2", "3"]])),
            .paragraph("After"),
        ])
        #expect(Markdown.blocks("this | that") == [.paragraph("this | that")])
    }

    @Test func quotesHoldBlocksAndKnowTheirLines() {
        #expect(Markdown.blocks("x\n> ## Q\n> - [ ] t\n\ny") == [
            .paragraph("x"), .quote([.heading(level: 2, text: "Q"), .item(Item(marker: .task(isDone: false, line: 2), level: 0, text: "t"))]),
            .paragraph("y"),
        ])
        #expect(!Markdown.blocks(String(repeating: ">", count: 50_000)).isEmpty)
    }

    @Test func checkingOff() {
        let notes = "Do:\n- [ ] one\n> * [X] two"
        #expect(Markdown.togglingTask(line: 1, text: "one", in: notes) == "Do:\n- [x] one\n> * [X] two")
        #expect(Markdown.togglingTask(line: 2, text: "two", in: notes) == "Do:\n- [ ] one\n> * [ ] two")
        #expect(Markdown.togglingTask(line: 1, text: "gone", in: notes) == notes)
        #expect(Markdown.togglingTask(line: 9, text: "", in: notes) == notes)
    }
}

/// The patterns that `Markdown` used before: the reference for what is a heading and what opens a fence.
@Suite struct MarkdownHeadingsAndFencesAsBefore {
    private static func oldHeading(_ line: String) -> Markdown.Block? {
        line.firstMatch(of: /^ {0,3}(#{1,6})(?:\s+(.*?))?(?:\s+#+)?\s*$/).map {
            .heading(level: $0.1.count, text: String($0.2 ?? ""))
        }
    }

    private static func oldStartsHeading(_ line: String) -> Bool { line.contains(/^ {0,3}#{1,6}(\s|$)/) }

    private static func oldFence(_ line: String) -> String? {
        line.firstMatch(of: /^\s*(`{3,}|~{3,})[^`]*$/).map { String($0.1) }
    }

    private static let lines = [
        "#", "# #", "#  #", "#  ##", "# ##  ", "# a #", "# a#", "# a # b", "# a # #", "# a  ##  ", "# a #b", "## ##", "#a", "#\ta",
        "#\t#", "#\u{A0}a", "#\u{3000}a\u{3000}#\u{3000}", "# \u{301}", "#\u{301} a", "# a \u{301}#", "# a #\u{301}", "# a\u{200B}",
        "###### six", "####### seven", " # one", "   # three", "    # four", "\t# tab", "# ", "#   ", "# a   ", "# a ## b ##",
        "~~~", "~~~~", "~~~ swift", "  ~~~swift", "    ~~~", "\t~~~", "~~~ `", "~~~`", "~~~ trailing text", "~~~~~a~~~",
        "~~`", "~~~\u{301}", "~~~ `\u{301}", "```", "````", "``` swift", "```swift extra", "``` a`b", "``", "~``", "x ~~~",
        "# ~~~", "~~~ # a", "a # b",
    ]

    @Test(arguments: lines) func asAFirstLine(_ line: String) {
        let first = Markdown.blocks(line).first
        if let mark = Self.oldFence(line) {
            guard case .code = first else {
                Issue.record("not a fence: \(line)")
                return
            }
            // The whole run is the mark: a shorter run does not close it, and one as long does.
            let blocks = Markdown.blocks("\(line)\nbody\n\(mark.dropLast())\n\(mark)\nafter")
            #expect(blocks == [.code("body\n\(mark.dropLast())", indent: 0), .paragraph("after")])
        } else if let heading = Self.oldHeading(line) {
            #expect(first == heading)
        } else {
            switch first {
            case .code, .heading: Issue.record("read as \(String(describing: first)): \(line)")
            default: break
            }
        }
    }

    @Test(arguments: lines) func afterAParagraph(_ line: String) {
        let blocks = Markdown.blocks("p\n" + line)
        if Self.oldFence(line) != nil || Self.oldStartsHeading(line) {
            #expect(blocks == [.paragraph("p")] + Markdown.blocks(line))
        } else {
            #expect(blocks.count == 1)
        }
    }
}

/// One long line must not freeze the notes. The bounds are test bounds, not product limits.
@Suite(.serialized) struct MarkdownLongLines {
    struct Shape: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let line: @Sendable (Int) -> String

        init(_ name: String, _ line: @escaping @Sendable (Int) -> String) {
            (testDescription, self.line) = (name, line)
        }
    }

    private static func run(_ text: String, _ count: Int) -> String { String(repeating: text, count: count) }

    static let shapes = [
        Shape("spaces") { run(" ", $0) },
        Shape("# spaces") { "# " + run(" ", $0) },
        Shape("#s") { run("#", $0) },
        Shape("# #s") { "# " + run("#", $0) },
        Shape("~s `") { run("~", $0) + "`" },
        Shape("# ~s `") { "# " + run("~", $0) + "`" },
        Shape("# a spaces b") { "# a" + run(" ", $0) + "b" },
        Shape("- spaces x") { "-" + run(" ", $0) + "x" },
        Shape("=s x") { run("=", $0) + "x" },
    ]

    /// The best of three, for the line alone and as a line after a paragraph.
    private static func seconds(_ line: String) -> Double {
        let clock = ContinuousClock()
        let best = (0..<3).map { _ in
            clock.measure {
                _ = Markdown.blocks(line)
                _ = Markdown.blocks("p\n" + line)
            }
        }.min()!
        return best / .seconds(1)
    }

    @Test(arguments: shapes) func aLongHeadingLineIsQuick(_ shape: Shape) {
        let line = "# " + shape.line(50_000)
        let seconds = Self.seconds(line)
        print("AC-24 \(shape.testDescription): \(seconds)")
        #expect(seconds < 1)
    }

    @Test(arguments: shapes) func timeGrowsWithLengthOnly(_ shape: Shape) {
        let short = Self.seconds(shape.line(2_000)), long = Self.seconds(shape.line(8_000))
        print("AC-25 \(shape.testDescription): \(short) \(long) x\(long / short)")
        #expect(long < short * 8)
    }
}

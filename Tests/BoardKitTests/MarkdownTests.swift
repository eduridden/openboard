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

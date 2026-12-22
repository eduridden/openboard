import BoardKit
import SwiftUI

/// Notes as formatted text. Checkboxes work; links open only web and mail addresses, since agents write notes too.
struct MarkdownView: View {
    let text: String
    /// Called with a task's line and text when its box is clicked.
    let toggle: (Int, String) -> Void

    var body: some View {
        BlockStack(blocks: Markdown.blocks(text), toggle: toggle)
            .textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { WebLink.isAllowed($0) ? .systemAction : .discarded })
    }
}

private struct BlockStack: View {
    let blocks: [Markdown.Block]
    let toggle: (Int, String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                BlockView(block: block, widestNumber: widestNumber, toggle: toggle)
                    .padding(.top, index == 0 ? 0 : gap(before: block, after: blocks[index - 1]))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Every number gets the room of the widest, so the text after 9. and 10. lines up.
    private var widestNumber: Int {
        blocks.reduce(0) { widest, block in
            if case .item(let item) = block, case .number(let number) = item.marker { max(widest, number) } else { widest }
        }
    }

    /// List items sit close together, and a heading stands closer to what it's about than to what came before.
    private func gap(before block: Markdown.Block, after last: Markdown.Block) -> CGFloat {
        switch (last, block) {
        case (.item(let last), .item(let item)): last.level == item.level && kind(last) != kind(item) ? 9 : 4
        case (_, .heading): 14
        case (.heading, _): 5
        default: 9
        }
    }

    /// Items of another kind right after a list are a list of their own.
    private func kind(_ item: Markdown.ListItem) -> Int {
        switch item.marker {
        case .bullet: 0
        case .number: 1
        case .task: 2
        }
    }
}

private struct BlockView: View {
    let block: Markdown.Block
    let widestNumber: Int
    let toggle: (Int, String) -> Void

    var body: some View {
        switch block {
        case .heading(let level, let text):
            InlineText(text)
                .font(level == 1 ? .title2.bold() : level == 2 ? .title3.weight(.semibold) : level == 3 ? .headline : .subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            InlineText(text)
        case .item(let item):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                marker(item)
                if isDone(item) { InlineText(item.text).foregroundStyle(.secondary) } else { InlineText(item.text) }
            }
            .padding(.leading, CGFloat(item.level) * 18)
        case .quote(let blocks):
            BlockStack(blocks: blocks, toggle: toggle)
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
                .overlay(alignment: .leading) { Capsule().fill(.tertiary).frame(width: 3) }
        case .code(let code, let indent):
            ScrollView(.horizontal) {
                Text(code).font(.callout.monospaced()).fixedSize().padding(10)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quinary, in: .rect(cornerRadius: 8))
            .padding(.leading, CGFloat(indent) * 18)
        case .table(let table):
            TableView(table: table)
        case .rule:
            Divider()
        }
    }

    private func isDone(_ item: Markdown.ListItem) -> Bool {
        if case .task(true, _) = item.marker { true } else { false }
    }

    @ViewBuilder private func marker(_ item: Markdown.ListItem) -> some View {
        switch item.marker {
        case .bullet:
            Text(item.level % 2 == 0 ? "•" : "◦").foregroundStyle(.secondary).frame(minWidth: 14).accessibilityHidden(true)
        case .number(let number):
            ZStack(alignment: .trailing) {
                Text("\(widestNumber).").hidden()
                Text("\(number).").foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(minWidth: 14, alignment: .trailing)
        case .task(let isDone, let line):
            Button { toggle(line, item.text) } label: {
                Image(systemName: isDone ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(minWidth: 14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? "Done" : "Not done")
        }
    }
}

private struct TableView: View {
    let table: Markdown.Table

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 6) {
                row(table.header).fontWeight(.semibold)
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, cells in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    row(cells)
                }
            }
            .padding(10)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(.quinary, in: .rect(cornerRadius: 8))
    }

    private func row(_ cells: [String]) -> some View {
        GridRow {
            ForEach(Array(cells.enumerated()), id: \.offset) { column, text in
                CellLayout { InlineText(text) }
                    .gridColumnAlignment(alignment(column))
            }
        }
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        switch table.alignments[column] {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

/// As wide as the text, up to a limit where it wraps. The height is that of the wrapped text, which a frame and
/// `fixedSize` don't give a row.
private struct CellLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        return text.sizeThatFits(ProposedViewSize(width: min(text.sizeThatFits(.unspecified).width, 260), height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// One block's text with its bold, italic, code, and links.
private struct InlineText: View {
    private let content: AttributedString

    init(_ text: String) {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        var content = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        var plain: [Range<AttributedString.Index>] = []
        for run in content.runs {
            if run.inlinePresentationIntent?.contains(.code) == true {
                content[run.range].backgroundColor = .secondary.opacity(0.15)
            } else if run.link == nil {
                plain.append(run.range)
            }
        }
        // Addresses typed without any Markdown around them are links too.
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            for range in plain {
                let text = String(content[range].characters)
                for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                    guard let url = match.url, WebLink.isAllowed(url), let found = Range(match.range, in: text) else { continue }
                    let start = content.index(range.lowerBound, offsetByCharacters: text.distance(from: text.startIndex, to: found.lowerBound))
                    let end = content.index(start, offsetByCharacters: text.distance(from: found.lowerBound, to: found.upperBound))
                    content[start..<end].link = url
                }
            }
        }
        self.content = content
    }

    var body: some View {
        Text(content).fixedSize(horizontal: false, vertical: true)
    }
}

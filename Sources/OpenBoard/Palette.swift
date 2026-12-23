import BoardKit
import SwiftUI

/// Quick Open: a floating Liquid Glass panel that finds items and projects and runs commands.
struct PaletteOverlay: View {
    @Environment(AppModel.self) private var model
    @ViewState private var query = ""
    @ViewState private var index = 0
    @FocusState private var isFocused: Bool

    private struct Entry: Identifiable {
        let id: String
        let title: String
        var detail = ""
        let symbol: String
        let run: () -> Void
    }

    var body: some View {
        let entries = entries
        ZStack(alignment: .top) {
            Color.black.opacity(0.12)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find items, projects, and commands", text: $query)
                        .textFieldStyle(.plain)
                        .focused($isFocused)
                        .onSubmit { run(entries) }
                        .onKeyPress(.downArrow) { step(1, entries.count) }
                        .onKeyPress(.upArrow) { step(-1, entries.count) }
                }
                .font(.title2)
                .padding(18)
                if !entries.isEmpty {
                    Divider()
                    list(entries)
                } else if !query.trimmed.isEmpty {
                    Divider()
                    Text("No Results").foregroundStyle(.secondary).padding(24)
                }
            }
            .frame(width: 580)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(.top, 90)
        }
        .onAppear { isFocused = true }
        .onExitCommand(perform: close)
        .onChange(of: query) { index = 0 }
        .accessibilityAddTraits(.isModal)
    }

    private func list(_ entries: [Entry]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { position, entry in
                        Button {
                            index = position
                            run(entries)
                        } label: {
                            HStack(spacing: 10) {
                                Group {
                                    if CustomIcon.isCustom(entry.symbol) { IconView(icon: entry.symbol, size: 13) }
                                    else { Image(systemName: entry.symbol) }
                                }
                                .frame(width: 22)
                                Text(entry.title).lineLimit(1)
                                Spacer()
                                Text(entry.detail).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(position == index ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 14))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(position == index ? .isSelected : [])
                    }
                }
                .padding(10)
            }
            .frame(maxHeight: 380)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: index) { if entries.indices.contains(index) { proxy.scrollTo(entries[index].id) } }
        }
    }

    private var entries: [Entry] {
        let words = query.lowercased().split(separator: " ")
        func matches(_ title: String) -> Bool { words.allSatisfy { title.lowercased().contains($0) } }
        let projects = model.library.activeProjects.filter { matches($0.name) || matches($0.key) }.map { project in
            // An emoji icon isn't a symbol name.
            Entry(id: project.id, title: project.name, detail: project.key,
                  symbol: CustomIcon.isCustom(project.icon) || project.icon.allSatisfy(\.isASCII) ? project.icon : "folder") {
                model.destination = .project(project.id)
            }
        }
        let items = model.library.search(query).prefix(20).map { item in
            Entry(id: item.id, title: item.title, detail: model.library.reference(item), symbol: item.kind.symbol) { model.open(item) }
        }
        return items + projects + commands.filter { matches($0.title) }
    }

    private var commands: [Entry] {
        var commands = [
            Entry(id: "home", title: "Go Home", detail: "⌘0", symbol: "house") { model.destination = .home },
            Entry(id: "project", title: "New Project", detail: "⇧⌘N", symbol: "folder.badge.plus") { model.sheet = .newProject },
            Entry(id: "import", title: "Import", detail: "⇧⌘I", symbol: "square.and.arrow.down") { model.isImporting = true },
        ]
        if !model.library.activeProjects.isEmpty {
            commands.insert(Entry(id: "item", title: "New Item", detail: "⌘N", symbol: "plus") { model.newItem() }, at: 0)
        }
        if model.project != nil {
            for page in Page.allCases {
                commands.append(Entry(id: page.rawValue, title: "Show \(page.title)", symbol: page.symbol) { model.page = page })
            }
        }
        return commands
    }

    private func step(_ amount: Int, _ count: Int) -> KeyPress.Result {
        if count > 0 { index = (index + amount + count) % count }
        return .handled
    }

    private func run(_ entries: [Entry]) {
        guard entries.indices.contains(index) else { return }
        close()
        entries[index].run()
    }

    private func close() { model.showsPalette = false }
}

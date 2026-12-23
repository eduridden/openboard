import Foundation

/// What importing a file would replace on the board, and what of the file it would leave out. Made from the file's bytes
/// and the board alone: looking writes nothing.
public struct ImportPreview: Sendable {
    /// One item as the question names it, on one line.
    public struct Line: Equatable, Sendable {
        /// Its reference and title.
        public let text: String
        /// Whether the board's copy was changed after the file's.
        public let isNewer: Bool
    }

    /// Thrown inside the import's locked edit when the board no longer matches what the question showed.
    public struct Changed: LocalizedError {
        public var errorDescription: String? { "The board changed while you were deciding, so nothing was imported." }
    }

    /// The board's items that the file has too, the newer ones first.
    public let replaced: [Line]
    /// The file's items that loading it drops.
    public let dropped: [Line]
    public let replacedProjects: Int
    public let replacedLanes: Int
    public let replacedTags: Int
    public let replacedModules: Int
    /// Items the file adds to projects the board already has.
    public let added: Int

    private let incoming: Library
    private let shown: Replaced

    public init(data: Data, board: Library) throws {
        var incoming = try Library(decoding: data)
        let written = incoming.items
        incoming.repair()
        self.incoming = incoming
        let shown = Replaced(by: incoming, on: board)
        self.shown = shown

        let theirs = Dictionary(grouping: incoming.history, by: \.itemID)
        let lines = incoming.items.compactMap { item -> Line? in
            guard let mine = shown.items[item.id] else { return nil }
            let isNewer = Self.changedAt(mine.item, mine.history) > Self.changedAt(item, theirs[item.id] ?? [])
            return Line(text: Self.line(board.reference(mine.item), mine.item.title), isNewer: isNewer)
        }
        replaced = lines.filter(\.isNewer) + lines.filter { !$0.isNewer }

        // As `repair()` does it: the first of a repeated id is kept, and only then asked for its project.
        var seen = Set<String>()
        dropped = written.filter { !seen.insert($0.id).inserted || incoming.project($0.projectID) == nil }
            .map { Line(text: Self.line(incoming.reference($0), $0.title), isNewer: false) }

        replacedProjects = shown.projects.count
        replacedLanes = shown.lanes.count
        replacedTags = shown.tags.count
        replacedModules = shown.modules.count
        added = incoming.items.count { board.item($0.id) == nil && board.project($0.projectID) != nil }
    }

    /// A file that replaces and drops nothing is imported without asking.
    public var needsConfirmation: Bool { !shown.isEmpty || !dropped.isEmpty }

    public var replacesSomething: Bool { !shown.isEmpty }

    /// The question's text. Names are flattened and cut, so none can add a line of its own.
    public var message: String {
        var lines: [String] = []
        let counts = [(replaced.count, "item"), (replacedProjects, "project"), (replacedLanes, "lane"),
                      (replacedTags, "label"), (replacedModules, "module")]
            .filter { $0.0 > 0 }.map { Self.count($0.0, $0.1) }
        if !counts.isEmpty { lines.append("Replaces \(counts.joined(separator: ", ")).") }
        let newer = replaced.count(where: \.isNewer)
        if newer > 0 {
            lines.append("\(newer) of these items \(newer == 1 ? "is" : "are") newer on your board.")
        }
        lines += Self.listed(replaced.map { $0.isNewer ? "\($0.text) (newer on your board)" : $0.text })
        if added > 0 { lines.append("Adds \(Self.count(added, "item")) to projects already on the board.") }
        if !dropped.isEmpty {
            lines.append("Leaves out \(Self.count(dropped.count, "item")) the file can't keep:")
            lines += Self.listed(dropped.map(\.text))
        }
        return lines.joined(separator: "\n")
    }

    /// Throws when `board` has more for the file to replace than was shown, or something shown has changed since.
    func check(_ board: Library) throws {
        guard shown.covers(Replaced(by: incoming, on: board)) else { throw Changed() }
    }

    private static func count(_ count: Int, _ thing: String) -> String { "\(count) \(thing)\(count == 1 ? "" : "s")" }

    private static func listed(_ lines: [String]) -> [String] {
        lines.count <= 10 ? lines : lines.prefix(10) + ["and \(lines.count - 10) more"]
    }

    private static func line(_ reference: String, _ title: String) -> String {
        "\(BoardChange.cut(reference)) \(BoardChange.cut(title))"
    }

    /// The latest history entry, wherever it stands in the list, or the creation when there is none.
    private static func changedAt(_ item: WorkItem, _ history: [Change]) -> Int64 {
        history.map(\.at).max() ?? item.createdAt
    }

    /// The board's own copies of what the file has under the same ids.
    private struct Replaced: Sendable {
        struct Item: Equatable, Sendable {
            var item: WorkItem
            var history: [Change]
        }

        var items: [String: Item] = [:]
        var projects: [String: Project] = [:]
        var lanes: [String: Lane] = [:]
        var tags: [String: Tag] = [:]
        var modules: [String: Module] = [:]

        init(by incoming: Library, on board: Library) {
            func matching<T: Identifiable>(_ mine: [T], _ theirs: [T]) -> [String: T] where T.ID == String {
                let ids = Set(theirs.map(\.id))
                return Dictionary(mine.filter { ids.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            }
            projects = matching(board.projects, incoming.projects)
            lanes = matching(board.lanes, incoming.lanes)
            tags = matching(board.tags, incoming.tags)
            modules = matching(board.modules, incoming.modules)
            let history = Dictionary(grouping: board.history, by: \.itemID)
            items = matching(board.items, incoming.items).mapValues { Item(item: $0, history: history[$0.id] ?? []) }
        }

        var isEmpty: Bool { items.isEmpty && projects.isEmpty && lanes.isEmpty && tags.isEmpty && modules.isEmpty }

        /// Whether everything in `now` is here, unchanged.
        func covers(_ now: Replaced) -> Bool {
            now.items.allSatisfy { items[$0.key] == $0.value }
                && now.projects.allSatisfy { projects[$0.key] == $0.value }
                && now.lanes.allSatisfy { lanes[$0.key] == $0.value }
                && now.tags.allSatisfy { tags[$0.key] == $0.value }
                && now.modules.allSatisfy { modules[$0.key] == $0.value }
        }
    }
}

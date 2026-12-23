import Foundation

/// What a Shortcuts or Spotlight action can do with the board. Plain Swift on a `Store`, so tests reach it without the app.
/// Reading never saves. Each write goes through `Store.edit` and `Library.acting(as:)`, like an agent's tool, so the
/// history names `name`, and nothing here deletes: the most an action does is archive.
public enum BoardActions {
    /// The name the history shows for a change made through an action. It is a usable agent name (a test pins that).
    public static let name = "Shortcuts"

    /// One item as an answer holds it. Every text is on one line and cut, so board text can't pass for the answer's own words.
    public struct ItemLine: Equatable, Sendable {
        /// Like WEB-12.
        public let reference: String
        public let title: String
        public let project: String
        public let lane: String
        /// The agent that claimed it, or empty.
        public let claimedBy: String

        /// A usual reference stays bare, so the next action can use it. A project key from an imported file can hold
        /// any words, so a reference that isn't a plain key and number is quoted like other board text.
        private var shownReference: String {
            reference.wholeMatch(of: /[A-Za-z0-9]{1,10}-[0-9]+/) != nil ? reference : quoted(reference)
        }

        /// The line a shortcut passes on. Each name from the board is in quote marks that nothing inside it can close,
        /// so a title can't pass for the lane or the claim.
        public var text: String {
            "\(shownReference) \(quoted(title)) (\(quoted(project)), \(quoted(lane)))"
                + (claimedBy.isEmpty ? "" : " claimed by \(quoted(claimedBy))")
        }
    }

    /// A project as a pick list holds it. The key is the value, so two projects with one name can't be mixed up.
    public struct ProjectChoice: Equatable, Sendable {
        public let key: String
        /// The name on one line and cut, with the key, so the user can tell which project it is.
        public let title: String
    }

    /// The active projects, in board order.
    public static func projectChoices(in store: Store) throws -> [ProjectChoice] {
        try store.load().library.activeProjects.map {
            ProjectChoice(key: $0.key, title: "\(BoardChange.cut($0.name)) (\(BoardChange.cut($0.key)))")
        }
    }

    /// The items not archived that sit in an In Progress lane, in board order, for the named project (its key or its
    /// name) or, with none, for every active project. An unknown or archived project is refused with the real names.
    /// A missing, unreadable, damaged or newer board file is refused with the `Store` message.
    public static func itemsInProgress(project: String? = nil, in store: Store) throws -> [ItemLine] {
        let library = try store.load().library
        let projects: [Project]
        if let project, !project.trimmed.isEmpty {
            projects = [try library.project(named: project)]
        } else {
            projects = library.activeProjects
        }
        return projects.flatMap { project in
            library.items(in: project.id).compactMap { item -> ItemLine? in
                guard let lane = library.lane(item.laneID), lane.status == .doing else { return nil }
                return line(item, project: project, lane: lane, in: library)
            }
        }
    }

    private static func line(_ item: WorkItem, project: Project, lane: Lane, in library: Library) -> ItemLine {
        ItemLine(
            reference: BoardChange.cut(library.reference(item)), title: BoardChange.cut(item.title),
            project: BoardChange.cut(project.name), lane: BoardChange.cut(lane.name),
            claimedBy: BoardChange.cut(item.agent))
    }

    /// The item as it stands, for an answer. Read after the change, so it shows the saved board.
    private static func line(_ id: String, in library: Library) throws -> ItemLine {
        guard let item = library.item(id), let project = library.project(item.projectID),
              let lane = library.lane(item.laneID) else { throw BoardError("That item is gone.") }
        return line(item, project: project, lane: lane, in: library)
    }

    /// Adds an item to the named project (its key or name), at the bottom of the named lane or of the first lane when
    /// none is named, and returns it with its reference. A blank title, an unknown project or lane, and an archived
    /// project are refused with the board's own words. The history shows `name` as who created it.
    @discardableResult
    public static func addItem(project: String, title: String, lane: String? = nil, notes: String? = nil,
                               in store: Store) throws -> ItemLine {
        let done = try store.edit { library in
            try library.acting(as: name) { library in
                let target = try library.project(named: project)
                var draft = WorkItem(projectID: target.id, title: title)
                if let lane, !lane.trimmed.isEmpty { draft.laneID = try library.lane(named: lane, in: target).id }
                if let notes { draft.notes = notes }
                return try library.add(draft).id
            }
        }
        return try line(done.value, in: done.after.library)
    }

    /// Moves an item to the top of the named lane (by name or status). An archived item and an unknown lane are refused,
    /// as the agent tool refuses them. An item already in that lane stays where it is.
    @discardableResult
    public static func moveItem(_ reference: String, toLane lane: String, in store: Store) throws -> ItemLine {
        let done = try store.edit { library in
            try library.acting(as: name) { library in
                let item = try library.item(named: reference)
                guard let project = library.project(item.projectID) else { throw BoardError("That project is gone.") }
                try library.refuseIfArchived(item)
                let target = try library.lane(named: lane, in: project, preferring: item.laneID)
                if target.id != item.laneID { library.moveToTop(item.id, ofLane: target.id) }
                return item.id
            }
        }
        return try line(done.value, in: done.after.library)
    }

    /// What archiving answers with: the item, and whether it was archived already (then nothing was changed).
    public struct Archived: Equatable, Sendable {
        public let item: ItemLine
        public let wasArchived: Bool
    }

    /// Archives an item and keeps it. One that is archived already is left alone and the answer says so.
    /// `restore_item`, or Restore in the app, brings it back.
    @discardableResult
    public static func archiveItem(_ reference: String, in store: Store) throws -> Archived {
        let done = try store.edit { library in
            try library.acting(as: name) { library -> (id: String, already: Bool) in
                let item = try library.item(named: reference)
                let already = item.archivedAt != nil
                library.setArchived([item.id], true)
                return (item.id, already)
            }
        }
        return Archived(item: try line(done.value.id, in: done.after.library), wasArchived: done.value.already)
    }
}

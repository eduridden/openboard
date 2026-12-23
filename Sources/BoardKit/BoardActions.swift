import Foundation

/// What a Shortcuts or Spotlight action can do with the board. Plain Swift on a `Store`, so tests reach it without the app.
/// This part only reads: it never saves, and it leaves the folder as it found it.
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
                return ItemLine(
                    reference: BoardChange.cut(library.reference(item)), title: BoardChange.cut(item.title),
                    project: BoardChange.cut(project.name), lane: BoardChange.cut(lane.name),
                    claimedBy: BoardChange.cut(item.agent))
            }
        }
    }
}

import Foundation

/// One change an agent made to a project itself, or to its lanes, labels or modules. Item history can't hold these,
/// because each of its entries names an item. It keeps the old and new values, so the change can be put back.
public struct BoardChange: Identifiable, Hashable, Sendable {
    /// What a lane was called and counted as. Where it stands in its list is its order.
    public struct LaneValue: Hashable, Codable, Sendable {
        public var id: String
        public var name: String
        public var status: Status

        init(_ lane: Lane) { (id, name, status) = (lane.id, lane.name, lane.status) }
    }

    /// What a change of lanes can alter on an item. Never its title or notes.
    public struct ItemState: Hashable, Codable, Sendable {
        public var laneID: String
        public var sortOrder: Int
        public var status: Status
        public var completedAt: Int64?
        public var agent: String
        public var agentSession: String

        init(_ item: WorkItem) {
            (laneID, sortOrder, status) = (item.laneID, item.sortOrder, item.status)
            (completedAt, agent, agentSession) = (item.completedAt, item.agent, item.agentSession)
        }

        enum CodingKeys: String, CodingKey {
            case status, agent, laneID = "lane_id", sortOrder = "sort_order", completedAt = "completed_at"
            case agentSession = "agent_session"
        }
    }

    public struct ItemChange: Hashable, Codable, Sendable {
        public var id: String
        public var before: ItemState
        public var after: ItemState
    }

    /// A label or a module before and after. There is no `old` when it was created and no `new` when it was removed.
    public struct Revision<Value: Hashable & Codable & Sendable>: Hashable, Codable, Sendable {
        public var old: Value?
        public var new: Value?
        /// For a removed one, the items that carried it.
        public var itemIDs: [String]

        init(old: Value?, new: Value?, itemIDs: [String] = []) { (self.old, self.new, self.itemIDs) = (old, new, itemIDs) }

        enum CodingKeys: String, CodingKey { case old, new, itemIDs = "items" }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            old = try c.decodeIfPresent(Value.self, forKey: .old)
            new = try c.decodeIfPresent(Value.self, forKey: .new)
            itemIDs = try c.decode([String].self, forKey: .itemIDs)
            if old == nil, new == nil {
                throw DecodingError.dataCorruptedError(forKey: .old, in: c, debugDescription: "A change needs a value.")
            }
        }
    }

    public enum Content: Hashable, Sendable {
        /// `wasArchived` is `nil` when the project was created.
        case project(name: String, wasArchived: Bool?, archived: Bool)
        /// The project's whole lane list before and after, and the items the change altered.
        case lanes(old: [LaneValue], new: [LaneValue], items: [ItemChange])
        case labels([Revision<Tag>])
        case modules([Revision<Module>])
    }

    public internal(set) var id: String
    public internal(set) var projectID: String
    public internal(set) var at: Int64
    /// The agent's name. Never empty and never "the user".
    public internal(set) var actor: String
    public internal(set) var content: Content

    init(projectID: String, actor: String, content: Content) {
        (id, self.projectID, at, self.actor, self.content) = (newID(), projectID, now(), actor, content)
    }
}

extension BoardChange: Codable {
    private enum Kind: String, Codable { case project, lanes, labels, modules }

    private enum CodingKeys: String, CodingKey {
        case id, at, actor, kind, name, archived, items, labels, modules
        case projectID = "project_id", wasArchived = "was_archived", oldLanes = "old_lanes", newLanes = "new_lanes"
    }

    /// Every field and list a kind needs has to be there: a record with a gap would put back the wrong thing.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        projectID = try c.decode(String.self, forKey: .projectID)
        at = try c.decode(Int64.self, forKey: .at)
        actor = Library.recordedName(try c.decode(String.self, forKey: .actor))
        content = switch try c.decode(Kind.self, forKey: .kind) {
        case .project:
            .project(name: try c.decode(String.self, forKey: .name),
                     wasArchived: try c.decodeIfPresent(Bool.self, forKey: .wasArchived),
                     archived: try c.decode(Bool.self, forKey: .archived))
        case .lanes:
            .lanes(old: try c.decode([LaneValue].self, forKey: .oldLanes),
                   new: try c.decode([LaneValue].self, forKey: .newLanes),
                   items: try c.decode([ItemChange].self, forKey: .items))
        case .labels: .labels(try c.decode([Revision<Tag>].self, forKey: .labels))
        case .modules: .modules(try c.decode([Revision<Module>].self, forKey: .modules))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(projectID, forKey: .projectID)
        try c.encode(at, forKey: .at)
        try c.encode(actor, forKey: .actor)
        switch content {
        case let .project(name, wasArchived, archived):
            try c.encode(Kind.project, forKey: .kind)
            try c.encode(name, forKey: .name)
            try c.encodeIfPresent(wasArchived, forKey: .wasArchived)
            try c.encode(archived, forKey: .archived)
        case let .lanes(old, new, items):
            try c.encode(Kind.lanes, forKey: .kind)
            try c.encode(old, forKey: .oldLanes)
            try c.encode(new, forKey: .newLanes)
            try c.encode(items, forKey: .items)
        case let .labels(labels):
            try c.encode(Kind.labels, forKey: .kind)
            try c.encode(labels, forKey: .labels)
        case let .modules(modules):
            try c.encode(Kind.modules, forKey: .kind)
            try c.encode(modules, forKey: .modules)
        }
    }
}

// MARK: - Recording

extension Library {
    /// What an agent that gives no usable name is recorded as.
    public static let unnamedAgent = "unnamed agent"

    /// An agent's name as it goes into a record. Empty and "the user", which is what the history calls the person,
    /// are never stored.
    static func recordedName(_ name: String) -> String {
        let name = name.trimmed
        return name.isEmpty || name.lowercased() == "the user" ? unnamedAgent : name
    }
}

extension Library {
    /// Compares the board with `before`, after an agent's change. The earlier records are kept exactly as they were,
    /// whatever the change did to them, and one is added for each project and kind of thing that differs.
    mutating func record(since before: Library) {
        let earlier = Dictionary(before.projects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let itemsBefore = Dictionary(before.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var records: [BoardChange] = [], altered: [(old: WorkItem, new: WorkItem)] = []
        for project in projects {
            let id = project.id
            func add(_ content: BoardChange.Content) { records.append(BoardChange(projectID: id, actor: actor, content: content)) }
            guard let was = earlier[id] else {
                // A new project is one record. Its lanes came with it.
                add(.project(name: project.name, wasArchived: nil, archived: project.archived))
                continue
            }
            if was.archived != project.archived {
                add(.project(name: project.name, wasArchived: was.archived, archived: project.archived))
            }

            let old = before.lanes(in: id).map(BoardChange.LaneValue.init), new = lanes(in: id).map(BoardChange.LaneValue.init)
            if old != new {
                let changed = items.compactMap { item -> (old: WorkItem, new: WorkItem)? in
                    guard item.projectID == id, let was = itemsBefore[item.id],
                          BoardChange.ItemState(was) != BoardChange.ItemState(item) else { return nil }
                    return (was, item)
                }
                altered += changed
                add(.lanes(old: old, new: new, items: changed.map {
                    BoardChange.ItemChange(id: $0.new.id, before: .init($0.old), after: .init($0.new))
                }))
            }

            let labels = revisions(before.tags.filter { $0.projectID == id }, tags.filter { $0.projectID == id }) { gone in
                before.items.filter { $0.tagIDs.contains(gone) }.map(\.id)
            }
            if !labels.isEmpty { add(.labels(labels)) }
            // Archived modules too, which `modules(in:)` leaves out.
            let groups = revisions(before.modules.filter { $0.projectID == id }, modules.filter { $0.projectID == id }) { gone in
                before.items.filter { $0.moduleID == gone }.map(\.id)
            }
            if !groups.isEmpty { add(.modules(groups)) }
        }
        recordItems(altered, since: before)
        boardHistory = before.boardHistory + records
    }

    private func revisions<Value: Identifiable & Hashable & Codable & Sendable>(
        _ old: [Value], _ new: [Value], carriers: (String) -> [String]
    ) -> [BoardChange.Revision<Value>] where Value.ID == String {
        let was = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = Set(new.map(\.id))
        return new.filter { was[$0.id] != $0 }.map { .init(old: was[$0.id], new: $0) }
            + old.filter { !kept.contains($0.id) }.map { .init(old: $0, new: nil, itemIDs: carriers($0.id)) }
    }

    /// Puts in each item's history what a change of lanes did to its status or claim, unless the change already wrote
    /// it there. An agent that made a lane count as something else, say, moved no item, so nothing was written.
    private mutating func recordItems(_ altered: [(old: WorkItem, new: WorkItem)], since before: Library) {
        guard !altered.isEmpty else { return }
        func counts(_ history: [Change]) -> [[String]: Int] {
            Dictionary(history.map { ([$0.itemID, $0.field], 1) }, uniquingKeysWith: +)
        }
        let then = counts(before.history), now = counts(history)
        for (old, new) in altered {
            func isUnwritten(_ field: String) -> Bool { now[[new.id, field], default: 0] <= then[[new.id, field], default: 0] }
            if old.status != new.status, isUnwritten("status") {
                var from = before.lane(old.laneID)?.name ?? "", to = lane(new.laneID)?.name ?? ""
                if old.laneID == new.laneID || from == to { (from, to) = (old.status.title, new.status.title) }
                record(new.id, "status", from, to)
            }
            if isUnwritten("agent") { record(new.id, "agent", old.agent, new.agent) }
        }
    }
}

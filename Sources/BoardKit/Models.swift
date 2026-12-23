import Foundation

/// What a lane counts as. An item's status is always the status of the lane it sits in.
public enum Status: String, Codable, CaseIterable, Sendable {
    case backlog, todo, doing, done

    public var title: String {
        switch self {
        case .backlog: "Backlog"
        case .todo: "To Do"
        case .doing: "In Progress"
        case .done: "Done"
        }
    }
}

public enum Priority: String, Codable, CaseIterable, Comparable, Sendable {
    case none, low, medium, high, urgent

    public var title: String {
        self == .none ? "No priority" : rawValue.capitalized
    }

    public var rank: Int { Self.allCases.firstIndex(of: self)! }

    public static func < (a: Self, b: Self) -> Bool { a.rank < b.rank }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        // OpenBoard files from before format 3 say "normal".
        self = Priority(rawValue: text) ?? .none
    }
}

public enum Kind: String, Codable, CaseIterable, Sendable {
    case task, bug, feature, improvement

    public var title: String { rawValue.capitalized }
}

public struct Project: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var notes = ""
    public var archived = false
    public var sortOrder = 0
    public var createdAt: Int64
    /// Prefix of item references, like `WEB` in `WEB-12`.
    public var key: String
    /// An SF Symbol name, an emoji, or `custom:` and the name of one of the user's own icons (`CustomIcon`).
    public var icon = "folder"
    public var color = "indigo"
    /// Up to three `#RRGGBB` colors behind the window.
    public var themeColors: [String] = []
    public var themeMode = "auto"
    public var themeIntensity = 50
    public var themeGrain = 0

    public init(id: String = newID(), name: String, key: String, createdAt: Int64 = now()) {
        self.id = id
        self.name = name
        self.key = key
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, notes, archived, key, icon, color
        case sortOrder = "sort_order", createdAt = "created_at", themeColors = "theme_colors"
        case themeMode = "theme_mode", themeIntensity = "theme_intensity", themeGrain = "theme_grain"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Int64.self, forKey: .createdAt)
        notes = try c.value(.notes, or: "")
        archived = try c.value(.archived, or: false)
        sortOrder = try c.value(.sortOrder, or: 0)
        key = try c.value(.key, or: "")
        icon = try c.value(.icon, or: "folder")
        color = try c.value(.color, or: "indigo")
        themeColors = try c.value(.themeColors, or: [])
        themeMode = try c.value(.themeMode, or: "auto")
        themeIntensity = try c.value(.themeIntensity, or: 50)
        themeGrain = try c.value(.themeGrain, or: 0)
    }
}

public struct Lane: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var projectID: String
    public var name: String
    public var status: Status
    public var sortOrder: Int

    public init(id: String = newID(), projectID: String, name: String, status: Status, sortOrder: Int) {
        self.id = id
        self.projectID = projectID
        self.name = name
        self.status = status
        self.sortOrder = sortOrder
    }

    enum CodingKeys: String, CodingKey {
        case id, name, status, projectID = "project_id", sortOrder = "sort_order"
    }
}

/// A colored label. Named `Tag` so it doesn't collide with SwiftUI's `Label`.
public struct Tag: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var projectID: String
    public var name: String
    public var color: String
    public var sortOrder: Int

    public init(id: String = newID(), projectID: String, name: String, color: String, sortOrder: Int) {
        self.id = id
        self.projectID = projectID
        self.name = name
        self.color = color
        self.sortOrder = sortOrder
    }

    enum CodingKeys: String, CodingKey {
        case id, name, color, projectID = "project_id", sortOrder = "sort_order"
    }
}

/// A larger piece of work that groups items, like an epic.
public struct Module: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var projectID: String
    public var name: String
    public var description: String
    public var sortOrder: Int
    public var archived: Bool

    public init(id: String = newID(), projectID: String, name: String, description: String = "", sortOrder: Int) {
        self.id = id
        self.projectID = projectID
        self.name = name
        self.description = description
        self.sortOrder = sortOrder
        archived = false
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, archived, projectID = "project_id", sortOrder = "sort_order"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        projectID = try c.decode(String.self, forKey: .projectID)
        name = try c.decode(String.self, forKey: .name)
        description = try c.value(.description, or: "")
        sortOrder = try c.value(.sortOrder, or: 0)
        archived = try c.value(.archived, or: false)
    }
}

public struct WorkItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var projectID: String
    public var laneID: String
    public var number: Int
    public var title: String
    public var notes = ""
    public var status: Status
    public var priority = Priority.none
    public var due: Day?
    public var sortOrder = 0
    public var createdAt: Int64
    public var completedAt: Int64?
    public var commitID: String?
    public var commitDate: String?
    public var tagIDs: [String] = []
    public var kind = Kind.task
    public var cycleID: String?
    public var moduleID: String?
    public var archivedAt: Int64?
    /// The AI agent working on it now, or empty.
    public var agent = ""
    public var agentSession = ""
    public var images: [Picture] = []
    /// In the file these are with the links between items, where OpenBoard keeps them.
    public var links: [WebLink] = []

    public init(id: String = newID(), projectID: String, laneID: String = "", number: Int = 0, title: String,
                status: Status = .backlog, createdAt: Int64 = now()) {
        self.id = id
        self.projectID = projectID
        self.laneID = laneID
        self.number = number
        self.title = title
        self.status = status
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, number, title, notes, status, priority, kind, agent, images
        case projectID = "project_id", laneID = "lane_id", due = "due_date", sortOrder = "sort_order"
        case createdAt = "created_at", completedAt = "completed_at", commitID = "commit_id"
        case commitDate = "commit_date", tagIDs = "label_ids", cycleID = "cycle_id", moduleID = "module_id"
        case archivedAt = "archived_at", agentSession = "agent_session"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        projectID = try c.decode(String.self, forKey: .projectID)
        title = try c.decode(String.self, forKey: .title)
        status = try c.decode(Status.self, forKey: .status)
        createdAt = try c.decode(Int64.self, forKey: .createdAt)
        laneID = try c.value(.laneID, or: "")
        number = try c.value(.number, or: 0)
        notes = try c.value(.notes, or: "")
        priority = try c.value(.priority, or: .none)
        due = try c.decodeIfPresent(Day.self, forKey: .due)
        sortOrder = try c.value(.sortOrder, or: 0)
        completedAt = try c.decodeIfPresent(Int64.self, forKey: .completedAt)
        commitID = try c.decodeIfPresent(String.self, forKey: .commitID)
        commitDate = try c.decodeIfPresent(String.self, forKey: .commitDate)
        tagIDs = try c.value(.tagIDs, or: [])
        kind = try c.value(.kind, or: .task)
        cycleID = try c.decodeIfPresent(String.self, forKey: .cycleID)
        moduleID = try c.decodeIfPresent(String.self, forKey: .moduleID)
        archivedAt = try c.decodeIfPresent(Int64.self, forKey: .archivedAt)
        agent = try c.value(.agent, or: "")
        agentSession = try c.value(.agentSession, or: "")
        images = try c.value(.images, or: [])
    }
}

/// A sidebar pin. The app pins items; pins to cycles and modules in imported files are kept as they are.
public struct Pin: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var projectID: String
    public var kind: String
    public var itemID: String
    public var sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id, kind, projectID = "project_id", itemID = "item_id", sortOrder = "sort_order"
    }
}

/// One change to an item, in the words people saw at the time.
public struct Change: Hashable, Codable, Sendable {
    public var itemID: String
    public var at: Int64
    public var field: String
    public var old: String
    public var new: String
    public var actor: String
    public var outcome: String

    public init(itemID: String, at: Int64 = now(), field: String, old: String = "", new: String = "",
                actor: String = "") {
        self.itemID = itemID
        self.at = at
        self.field = field
        self.old = old
        self.new = new
        self.actor = actor
        outcome = ""
    }

    enum CodingKeys: String, CodingKey {
        case at, field, actor, outcome, itemID = "task_id", old = "old_value", new = "new_value"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemID = try c.decode(String.self, forKey: .itemID)
        at = try c.decode(Int64.self, forKey: .at)
        field = try c.decode(String.self, forKey: .field)
        old = try c.value(.old, or: "")
        new = try c.value(.new, or: "")
        actor = try c.value(.actor, or: "")
        outcome = try c.value(.outcome, or: "")
    }
}

extension KeyedDecodingContainer {
    func value<T: Decodable>(_ key: Key, or fallback: T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback
    }
}

public func newID() -> String { UUID().uuidString.lowercased() }
public func now() -> Int64 { Int64(Date.now.timeIntervalSince1970 * 1000) }

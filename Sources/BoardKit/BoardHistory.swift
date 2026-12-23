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

        /// Equal in everything but where the item stands in its lane.
        func matchesApartFromOrder(_ other: ItemState) -> Bool {
            var copy = self
            copy.sortOrder = other.sortOrder
            return copy == other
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

// MARK: - Showing

// A record can come from an imported file, so its text is shown with nothing in it that could break a line or hide,
// and it is never used as a key that has to be unique.
extension BoardChange {
    /// Text from a record on one line: runs of spaces, line breaks and invisible or direction-changing characters
    /// become one space. What joins an emoji together stays.
    public static func shown(_ text: String) -> String {
        let scalars = Array(text.unicodeScalars)
        func isEmoji(_ index: Int) -> Bool {
            scalars.indices.contains(index) && scalars[index].value > 0x2000 && scalars[index].properties.isEmoji
        }
        var result = String.UnicodeScalarView(), gap = false
        for (index, scalar) in scalars.enumerated() {
            let properties = scalar.properties
            var hidden = properties.isWhitespace || properties.isDefaultIgnorableCodePoint
            switch properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned: hidden = true
            default: break
            }
            if scalar.value == 0xFE0F, !gap, result.last?.properties.isEmoji == true { hidden = false }
            // A joiner between two emoji, the first perhaps with a skin tone or a presentation selector.
            if scalar.value == 0x200D, isEmoji(index + 1), isEmoji(index - 1) || result.last?.value == 0xFE0F { hidden = false }
            if hidden {
                gap = true
                continue
            }
            if gap, !result.isEmpty { result.append(" ") }
            gap = false
            result.append(scalar)
        }
        return String(result)
    }

    /// `shown`, and only the start of a long text, marked as cut. A display cut: what is stored stays whole.
    static func cut(_ text: String) -> String {
        let text = shown(text)
        return text.count > 80 ? "\(text.prefix(80))…" : text
    }

    private static func name(_ text: String) -> String {
        let text = shown(text)
        return text.isEmpty ? "(no visible name)" : text
    }

    /// A name as a sentence holds it, cut so that a long one can't push what was done out of view.
    private static func word(_ text: String) -> String { cut(name(text)) }

    private static func quoted(_ text: String) -> String { "“\(word(text))”" }

    /// What the change did, in plain words with the old and new values. It doesn't say who.
    public var summary: String {
        switch content {
        case let .project(name, wasArchived, archived):
            let project = "the project \(Self.quoted(name))"
            guard let wasArchived else { return "Created \(project)" }
            return "\(archived ? "Archived" : "Restored") \(project) (was \(wasArchived ? "archived" : "active"))"
        case let .lanes(old, new, _): return Self.sentences(Self.lanes(old, new), or: "Changed the lanes")
        case let .labels(labels):
            return Self.sentences(labels.map { Self.words($0, "label", name: \.name, about: { "(\(Self.word($0.color)))" }) {
                var parts: [String] = []
                if $0.color != $1.color { parts.append("color \(Self.word($0.color)) to \(Self.word($1.color))") }
                return parts
            } }, or: "Changed the labels")
        case let .modules(modules):
            return Self.sentences(modules.map { Self.words($0, "module", name: \.name, about: { _ in "" }) {
                var parts: [String] = []
                if $0.description != $1.description {
                    parts.append("description “\(Self.cut($0.description))” to “\(Self.cut($1.description))”")
                }
                if $0.archived != $1.archived { parts.append($1.archived ? "archived" : "no longer archived") }
                return parts
            } }, or: "Changed the modules")
        }
    }

    /// The names of the lanes, labels or modules that putting this back would remove. A project is only archived.
    public var removes: [String] {
        switch content {
        case .project:
            return []
        case let .lanes(old, new, _):
            let kept = Set(old.map(\.id))
            return new.filter { !kept.contains($0.id) }.map { Self.name($0.name) }
        case let .labels(labels):
            return labels.compactMap { $0.old == nil ? $0.new.map { Self.name($0.name) } : nil }
        case let .modules(modules):
            return modules.compactMap { $0.old == nil ? $0.new.map { Self.name($0.name) } : nil }
        }
    }

    private static func sentences(_ parts: [String], or fallback: String) -> String {
        let text = parts.joined(separator: "; ")
        return text.isEmpty ? fallback : text.prefix(1).uppercased() + text.dropFirst()
    }

    private static func lanes(_ old: [LaneValue], _ new: [LaneValue]) -> [String] {
        let was = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = Set(new.map(\.id))
        var parts: [String] = []
        for lane in new {
            guard let old = was[lane.id] else {
                parts.append("added lane \(quoted(lane.name)) (\(lane.status.title))")
                continue
            }
            if old.name != lane.name { parts.append("renamed lane \(quoted(old.name)) to \(quoted(lane.name))") }
            if old.status != lane.status {
                parts.append("lane \(quoted(lane.name)) now counts as \(lane.status.title), was \(old.status.title)")
            }
        }
        for lane in old where !kept.contains(lane.id) {
            parts.append("removed lane \(quoted(lane.name)) (\(lane.status.title))")
        }
        let before = old.filter { kept.contains($0.id) }, after = new.filter { was[$0.id] != nil }
        if before.map(\.id) != after.map(\.id) {
            func list(_ lanes: [LaneValue]) -> String { lanes.map { quoted($0.name) }.joined(separator: ", ") }
            parts.append("reordered the lanes from \(list(before)) to \(list(after))")
        }
        return parts
    }

    private static func words<Value>(
        _ revision: Revision<Value>, _ what: String, name: (Value) -> String, about: (Value) -> String,
        differences: (Value, Value) -> [String]
    ) -> String {
        switch (revision.old, revision.new) {
        case let (old?, new?):
            let parts = differences(old, new).joined(separator: ", ")
            if name(old) != name(new) {
                let renamed = "renamed \(what) \(quoted(name(old))) to \(quoted(name(new)))"
                return parts.isEmpty ? renamed : "\(renamed) (\(parts))"
            }
            return "\(what) \(quoted(name(old))): \(parts.isEmpty ? "moved in the list" : parts)"
        case let (old?, nil): return ["removed \(what) \(quoted(name(old)))", about(old)].joined(separator: " ").trimmed
        case let (nil, new?): return ["created \(what) \(quoted(name(new)))", about(new)].joined(separator: " ").trimmed
        case (nil, nil): return ""
        }
    }
}

// MARK: - Putting back

/// A label or a module, as far as putting one back cares.
private protocol Grouping: Identifiable, Hashable, Codable, Sendable where ID == String {
    var projectID: String { get }
    var name: String { get }
}

extension Tag: Grouping {}
extension Module: Grouping {}

extension Library {
    /// Puts back what an agent's record says it changed, as the user. It refuses, changing nothing, unless that is still
    /// as the change left it, so records of one thing go back newest first. A record can come from an imported file, so
    /// nothing in it is trusted. The record is kept.
    public mutating func putBack(_ record: BoardChange) throws {
        // Only a record that is on the board, and exactly as it is there.
        guard boardHistory.first(where: { $0.id == record.id }) == record else {
            throw BoardError("That record is gone or has changed.")
        }
        guard let project = projects.firstIndex(where: { $0.id == record.projectID }) else {
            throw BoardError("That project is gone.")
        }
        // A real record always holds a change. One that doesn't could be "put back" again and again.
        let holdsAChange = switch record.content {
        case let .project(_, wasArchived, archived): wasArchived != archived
        case let .lanes(old, new, _): old != new
        case let .labels(labels): !labels.isEmpty && labels.allSatisfy { $0.old != $0.new }
        case let .modules(modules): !modules.isEmpty && modules.allSatisfy { $0.old != $0.new }
        }
        guard holdsAChange else { throw BoardError("This record holds no change to put back.") }
        // All of it or none of it.
        var next = self
        next.actor = ""
        switch record.content {
        case let .project(_, wasArchived, archived):
            // A created project is archived, never removed.
            let target = wasArchived ?? true
            guard next.projects[project].archived == archived, target != archived else {
                throw BoardError("The project has been archived or restored since, so this can't be put back.")
            }
            next.projects[project].archived = target
        case let .lanes(old, new, items):
            try next.putBackLanes(of: record.projectID, old: old, new: new, items: items)
        case let .labels(labels):
            try next.putBackLabels(labels, of: record.projectID)
        case let .modules(modules):
            try next.putBackModules(modules, of: record.projectID)
        }
        next.repair()
        next.actor = actor
        self = next
    }

    private mutating func putBackLanes(of projectID: String, old: [BoardChange.LaneValue], new: [BoardChange.LaneValue],
                                       items changes: [BoardChange.ItemChange]) throws {
        let current = lanes(in: projectID)
        guard current.map(BoardChange.LaneValue.init) == new else {
            throw BoardError("The project's lanes have changed since, so this can't be put back.")
        }
        let restored = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let elsewhere = Set(lanes.filter { $0.projectID != projectID }.map(\.id))
        guard !old.isEmpty, restored.count == old.count,
              old.allSatisfy({ !$0.id.isEmpty && !$0.name.trimmed.isEmpty && !elsewhere.contains($0.id) }),
              changes.allSatisfy({ restored[$0.before.laneID] != nil })
        else { throw BoardError("This record doesn't hold a usable list of lanes, so it can't be put back.") }

        // Where the items of a lane that goes are sent: the lane before it that stays, else the one after.
        var neighbour: [String: String] = [:], previous: String?, waiting: [String] = []
        for lane in current {
            if restored[lane.id] != nil {
                previous = lane.id
                for id in waiting { neighbour[id] = lane.id }
                waiting = []
            } else if let previous {
                neighbour[lane.id] = previous
            } else {
                waiting.append(lane.id)
            }
        }

        let change = Dictionary(changes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let laneNames = Dictionary(current.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let was = items
        var homeless: [Int] = [], end: [String: Int] = [:]
        for index in items.indices where items[index].projectID == projectID {
            let item = items[index]
            // Still as the change left it. Where it stands in its lane changes whenever another item moves there, so
            // that alone doesn't count as moved.
            if let change = change[item.id], BoardChange.ItemState(item).matchesApartFromOrder(change.after) {
                let before = change.before, after = change.after, lane = restored[before.laneID]!
                if before.laneID != after.laneID || item.sortOrder == after.sortOrder {
                    items[index].sortOrder = clamped(before.sortOrder)
                }
                items[index].laneID = lane.id
                items[index].status = lane.status
                items[index].completedAt = lane.status == .done
                    ? min(max(before.completedAt ?? BoardKit.now(), 0), BoardKit.now()) : nil
                (items[index].agent, items[index].agentSession) = (before.agent, before.agentSession)
            } else if let lane = restored[item.laneID] {
                follow(index, lane.status)
            } else {
                homeless.append(index)
                continue
            }
            let laneID = items[index].laneID
            end[laneID] = max(end[laneID] ?? -1, items[index].sortOrder)
        }
        // What has nowhere to be joins the end of the neighbouring lane, keeping the order it had.
        for index in homeless.sorted(by: { items[$0].sortOrder < items[$1].sortOrder }) {
            let lane = restored[neighbour[items[index].laneID] ?? old[0].id]!
            items[index].laneID = lane.id
            items[index].sortOrder = clamped(end[lane.id] ?? -1) + 1
            end[lane.id] = items[index].sortOrder
            follow(index, lane.status)
        }

        lanes.removeAll { $0.projectID == projectID }
        lanes += old.enumerated().map { Lane(id: $1.id, projectID: projectID, name: $1.name, status: $1.status, sortOrder: $0) }

        for (old, new) in zip(was, items) where old != new {
            if old.laneID != new.laneID || old.status != new.status {
                recordStatus(old, new, oldLane: laneNames[old.laneID], newLane: restored[new.laneID]?.name)
            }
            record(new.id, "agent", old.agent, new.agent)
        }
    }

    /// An item that keeps its own values takes what its lane counts as, and keeps any claim: one made after the
    /// recorded change is never overwritten.
    private mutating func follow(_ index: Int, _ status: Status) {
        guard items[index].status != status else { return }
        items[index].status = status
        items[index].completedAt = status == .done ? BoardKit.now() : nil
    }

    /// A number from a record, kept where adding to it can't overflow.
    private func clamped(_ number: Int) -> Int { min(max(number, -1_000_000_000), 1_000_000_000) }

    /// Checks each label or module against the board before changing any, then swaps the new values for the old ones.
    private func putting<Value: Grouping>(
        _ revisions: [BoardChange.Revision<Value>], into list: [Value], of projectID: String
    ) throws -> [Value] {
        let present = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>(), created = Set<String>(), back: [String: Value] = [:], returning: [Value] = []
        for revision in revisions {
            let values = [revision.old, revision.new].compactMap(\.self)
            guard let id = values.first?.id, seen.insert(id).inserted,
                  values.allSatisfy({ $0.id == id && $0.projectID == projectID }),
                  revision.old?.name.trimmed.isEmpty != true,
                  present[id].map({ $0.projectID == projectID }) ?? true
            else { throw BoardError("This record doesn't match this project, so it can't be put back.") }
            guard present[id] == revision.new else {
                let name = BoardChange.shown(values.last!.name)
                throw BoardError("“\(name)” has changed since, so this can't be put back.")
            }
            switch (revision.old, revision.new) {
            case (nil, _): created.insert(id)
            case let (old?, nil): returning.append(old)
            case let (old?, _?): back[id] = old
            }
        }
        return list.filter { !created.contains($0.id) }.map { back[$0.id] ?? $0 } + returning
    }

    private mutating func putBackLabels(_ revisions: [BoardChange.Revision<Tag>], of projectID: String) throws {
        let result = try putting(revisions, into: tags, of: projectID)
        let created = Set(revisions.filter { $0.old == nil }.compactMap(\.new?.id))
        if let used = items.lazy.flatMap(\.tagIDs).first(where: created.contains) {
            let name = BoardChange.shown(tags.first { $0.id == used }?.name ?? "")
            throw BoardError("Items still carry the label “\(name)”. Take it off them first.")
        }
        // Names are checked at the end, so two that swapped can swap back.
        func key(_ tag: Tag) -> String { tag.name.trimmed.lowercased() }
        let count = Dictionary(result.filter { $0.projectID == projectID }.map { (key($0), 1) }, uniquingKeysWith: +)
        for old in revisions.compactMap(\.old) where count[key(old), default: 0] > 1 {
            throw BoardError("This project has another label called “\(BoardChange.shown(old.name))” now.")
        }
        tags = result
        carry(revisions) { item, id in
            if !item.tagIDs.contains(id) { item.tagIDs.append(id) }
        }
    }

    private mutating func putBackModules(_ revisions: [BoardChange.Revision<Module>], of projectID: String) throws {
        let result = try putting(revisions, into: modules, of: projectID)
        let created = Set(revisions.filter { $0.old == nil }.compactMap(\.new?.id))
        if let used = items.lazy.compactMap(\.moduleID).first(where: created.contains) {
            throw BoardError("Items are still in the module “\(BoardChange.shown(module(used)?.name ?? ""))”. Move them out first.")
        }
        modules = result
        // As the user's own delete does. Only an imported file can have pinned a module.
        pins.removeAll { $0.kind != "task" && $0.projectID == projectID && created.contains($0.itemID) }
        carry(revisions) { item, id in
            if item.moduleID == nil { item.moduleID = id }
        }
    }

    /// Gives a removed label or module back to the recorded items that are still in the project.
    private mutating func carry<Value: Grouping>(_ revisions: [BoardChange.Revision<Value>],
                                                 _ give: (inout WorkItem, String) -> Void) {
        let index = Dictionary(items.indices.map { (items[$0].id, $0) }, uniquingKeysWith: { first, _ in first })
        for revision in revisions where revision.new == nil {
            guard let old = revision.old else { continue }
            for id in revision.itemIDs {
                if let at = index[id], items[at].projectID == old.projectID { give(&items[at], old.id) }
            }
        }
    }
}

// MARK: - For the Agent Changes window

/// What putting a record back would alter now: how many items, and how many of those in their claim.
public struct PutBackEffect: Equatable, Sendable {
    public var items: Int
    public var claims: Int
}

extension Library {
    /// The records by time, newest first. An import adds older ones at the end, so the order they are kept in won't
    /// do; of two made at the same moment, the one kept later comes first.
    public var newestBoardChanges: [BoardChange] {
        boardHistory.enumerated().sorted { ($0.element.at, $0.offset) > ($1.element.at, $1.offset) }.map(\.element)
    }

    /// What putting `record` back would alter now, found by doing it to a copy. `nil` when it would be refused.
    public func putBackEffect(_ record: BoardChange) -> PutBackEffect? {
        var copy = self
        guard (try? copy.putBack(record)) != nil else { return nil }
        let now = Dictionary(copy.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let changed = items.filter { now[$0.id] != $0 }
        return PutBackEffect(items: changed.count, claims: changed.count {
            now[$0.id]?.agent != $0.agent || now[$0.id]?.agentSession != $0.agentSession
        })
    }
}

// MARK: - Recording

extension Library {
    /// What an agent that gives no usable name is recorded as.
    public static let unnamedAgent = "unnamed agent"

    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber: true
        default: false
        }
    }

    /// What the history and the app call the person, as letters and digits only.
    private static let personNames: Set<String> = ["theuser", "user", "you"]

    /// Cyrillic and Greek letters that look like a Latin letter of those names. The list can't be complete.
    private static let lookAlikes: [Unicode.Scalar: String] = [
        "\u{422}": "t", "\u{442}": "t", "\u{3A4}": "t", "\u{3C4}": "t",
        "\u{41D}": "h", "\u{43D}": "h", "\u{4BA}": "h", "\u{4BB}": "h", "\u{397}": "h",
        "\u{415}": "e", "\u{435}": "e", "\u{395}": "e", "\u{3B5}": "e",
        "\u{3C5}": "u",
        "\u{405}": "s", "\u{455}": "s",
        "\u{433}": "r",
        "\u{423}": "y", "\u{443}": "y", "\u{4AE}": "y", "\u{4AF}": "y", "\u{3A5}": "y", "\u{3B3}": "y",
        "\u{41E}": "o", "\u{43E}": "o", "\u{39F}": "o", "\u{3BF}": "o",
    ]

    /// Only the letters and digits count, without their width, style, accents or case, and with look-alikes read as the
    /// letters they look like. Nothing here depends on the Mac's language.
    private static func readsAsThePerson(_ name: String) -> Bool {
        var read = ""
        // ASCII that is no letter or digit can't turn into one, so it is passed over at once.
        for character in name.unicodeScalars where !character.isASCII || isLetterOrDigit(character) {
            // One at a time: normalizing a long run of accents as a whole can take very long.
            for scalar in String(character).decomposedStringWithCompatibilityMapping.unicodeScalars where isLetterOrDigit(scalar) {
                read += lookAlikes[scalar] ?? scalar.properties.lowercaseMapping
                if read.utf8.count > "theuser".utf8.count { return false }
            }
        }
        return personNames.contains(read)
    }

    /// The most of an agent's name that is kept, in Unicode scalars: one character can carry any number of accents.
    private static let longestAgentName = 64

    /// The name to use for an agent, or `nil` when it gives none that can be. A long name is cut, not refused. A name
    /// that would draw blank (no letter or digit, like a braille blank or a lone accent), and one that reads as the
    /// person, whole or cut, are never used. Both are judged by what of the name can be seen, and a name that is used is
    /// otherwise kept as it is.
    public static func usableName(_ name: String) -> String? {
        let whole = name.trimmed
        let cut = String(String.UnicodeScalarView(whole.unicodeScalars.prefix(longestAgentName))).trimmed
        let visible = BoardChange.shown(cut)
        guard visible.unicodeScalars.contains(where: isLetterOrDigit), !readsAsThePerson(visible),
              cut == whole || !readsAsThePerson(BoardChange.shown(whole)) else { return nil }
        return cut
    }

    /// An agent's name as it goes into a claim or a record, and is drawn.
    public static func recordedName(_ name: String) -> String { usableName(name) ?? unnamedAgent }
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
                recordStatus(old, new, oldLane: before.lane(old.laneID)?.name, newLane: lane(new.laneID)?.name)
            }
            if isUnwritten("agent") { record(new.id, "agent", old.agent, new.agent) }
        }
    }

    /// Puts a change of lane or status in the item's history: by lane name, or by status where the names don't tell
    /// the two apart.
    private mutating func recordStatus(_ old: WorkItem, _ new: WorkItem, oldLane: String?, newLane: String?) {
        var from = oldLane ?? "", to = newLane ?? ""
        if old.laneID == new.laneID || from == to { (from, to) = (old.status.title, new.status.title) }
        record(new.id, "status", from, to)
    }
}

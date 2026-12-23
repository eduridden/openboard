import Foundation

public struct BoardError: LocalizedError, Equatable {
    /// An ordinary refusal, or why a data file couldn't be read.
    public enum Kind: Sendable { case refusal, newerFormat, damagedFile, unreadableFile, missingFile }

    public let message: String
    public let kind: Kind
    public init(_ message: String) { self.init(message, kind: .refusal) }
    public init(_ message: String, kind: Kind) { (self.message, self.kind) = (message, kind) }
    public var errorDescription: String? { message }
}

/// Everything the app knows, as one value. Every edit is a method here, so undo is "put the old value back".
/// On disk it is an OpenBoard export file (format 14), so either app can open the other's data.
public struct Library: Equatable, Sendable {
    public internal(set) var projects: [Project] = []
    public internal(set) var lanes: [Lane] = []
    public internal(set) var tags: [Tag] = []
    public internal(set) var modules: [Module] = []
    public internal(set) var items: [WorkItem] = []
    public internal(set) var pins: [Pin] = []
    public internal(set) var history: [Change] = []
    /// What agents changed about projects, lanes, labels and modules, oldest first.
    public internal(set) var boardHistory: [BoardChange] = []
    var cycles: [JSONValue] = []
    var links: [JSONValue] = []
    var outsideLinks: [JSONValue] = []
    /// Per project, the highest number a deleted item had, so numbers are never reused.
    var retiredNumbers: [String: Int] = [:]
    /// Who is editing, for the history; empty for the person using the app. Not saved.
    var actor = ""

    public init() {}
}

// MARK: - Reading

extension Library {
    public var activeProjects: [Project] {
        projects.filter { !$0.archived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func project(_ id: String) -> Project? { projects.first { $0.id == id } }
    public func item(_ id: String) -> WorkItem? { items.first { $0.id == id } }
    public func lane(_ id: String) -> Lane? { lanes.first { $0.id == id } }
    public func module(_ id: String) -> Module? { modules.first { $0.id == id } }

    public func lanes(in projectID: String) -> [Lane] {
        lanes.filter { $0.projectID == projectID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func tags(in projectID: String) -> [Tag] {
        tags.filter { $0.projectID == projectID }.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func modules(in projectID: String) -> [Module] {
        modules.filter { $0.projectID == projectID && !$0.archived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Items on the board (not archived), lane by lane in board order.
    public func items(in projectID: String) -> [WorkItem] {
        let order = Dictionary(uniqueKeysWithValues: lanes(in: projectID).enumerated().map { ($1.id, $0) })
        return items.filter { $0.projectID == projectID && $0.archivedAt == nil }
            .sorted { (order[$0.laneID] ?? 0, $0.sortOrder) < (order[$1.laneID] ?? 0, $1.sortOrder) }
    }

    public func items(inLane laneID: String) -> [WorkItem] {
        items.filter { $0.laneID == laneID && $0.archivedAt == nil }.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func archivedItems(in projectID: String) -> [WorkItem] {
        items.filter { $0.projectID == projectID && $0.archivedAt != nil }.sorted { $0.archivedAt! > $1.archivedAt! }
    }

    public func reference(_ item: WorkItem) -> String {
        "\(project(item.projectID)?.key ?? "?")-\(item.number)"
    }

    /// Newest first.
    public func history(of itemID: String) -> [Change] {
        history.filter { $0.itemID == itemID }.reversed()
    }

    public func pinnedItems(in projectID: String) -> [WorkItem] {
        pins.filter { $0.projectID == projectID && $0.kind == "task" }.sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { item($0.itemID) }.filter { $0.archivedAt == nil }
    }

    public func isPinned(_ itemID: String) -> Bool { pins.contains { $0.itemID == itemID } }

    /// Unfinished items in active projects, for Home.
    public var openItems: [WorkItem] {
        let active = Set(activeProjects.map(\.id))
        return items.filter { active.contains($0.projectID) && $0.archivedAt == nil && $0.status != .done }
    }

    /// Items with every word of `query` somewhere in their reference, title, notes, labels, or module.
    /// Title and reference hits come first.
    public func search(_ query: String) -> [WorkItem] {
        let words = Self.words(query)
        guard !words.isEmpty else { return [] }
        let active = Set(activeProjects.map(\.id))
        let hits: [(item: WorkItem, score: Int)] = items.compactMap { item in
            guard active.contains(item.projectID), item.archivedAt == nil, matches(item, words: words) else { return nil }
            let head = Self.fold("\(reference(item)) \(item.title)")
            return (item, words.filter { head.contains($0) }.count * 2 + (item.status == .done ? 0 : 1))
        }
        return hits.sorted { ($0.score, $0.item.createdAt) > ($1.score, $1.item.createdAt) }.map(\.item)
    }

    public func matches(_ item: WorkItem, query: String) -> Bool { matches(item, words: Self.words(query)) }

    private func matches(_ item: WorkItem, words: [String]) -> Bool {
        let tagNames = tags.filter { item.tagIDs.contains($0.id) }.map(\.name).joined(separator: " ")
        let moduleName = item.moduleID.flatMap(module)?.name ?? ""
        let linkText = item.links.map { "\($0.title) \($0.url.absoluteString)" }.joined(separator: " ")
        let text = Self.fold("\(reference(item)) \(item.title) \(item.notes) \(tagNames) \(moduleName) \(linkText)")
        return words.allSatisfy { text.contains($0) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func words(_ query: String) -> [String] { fold(query).split(separator: " ").map(String.init) }
}

// MARK: - Projects

extension Library {
    /// Initials of a longer name, else its first three letters: "Personal Website" gives "PW", "Website" gives "WEB".
    public func suggestedKey(for name: String) -> String {
        let words = name.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        var base = (words.count > 1 ? String(words.compactMap(\.first)) : String(words.first?.prefix(3) ?? "")).uppercased()
        base = String(base.prefix(5))
        if base.first?.isLetter != true { base = "PRJ" }
        let taken = Set(projects.map(\.key))
        if !taken.contains(base) { return base }
        return (2...).lazy.map { "\(base.prefix(5 - String($0).count))\($0)" }.first { !taken.contains($0) }!
    }

    public func validatedKey(_ text: String, for projectID: String? = nil) throws -> String {
        let key = text.trimmed.uppercased()
        guard (1...5).contains(key.count), key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), key.first!.isLetter
        else { throw BoardError("A project key is 1 to 5 letters or digits and starts with a letter.") }
        if let other = projects.first(where: { $0.key == key && $0.id != projectID }) {
            throw BoardError("\(other.name) already uses the key \(key).")
        }
        return key
    }

    @discardableResult
    public mutating func addProject(name: String, key: String = "", icon: String = "folder", colors: [String] = []) throws -> Project {
        let name = try required(name, "project")
        var project = Project(name: name, key: try validatedKey(key.trimmed.isEmpty ? suggestedKey(for: name) : key))
        project.icon = icon
        project.themeColors = Array(colors.prefix(3))
        project.sortOrder = next(projects.map(\.sortOrder))
        projects.append(project)
        for (order, status) in Status.allCases.enumerated() {
            lanes.append(Lane(projectID: project.id, name: status.title, status: status, sortOrder: order))
        }
        return project
    }

    public mutating func update(_ project: Project) throws {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { throw BoardError("That project is gone.") }
        var project = project
        project.name = try required(project.name, "project")
        project.key = try validatedKey(project.key, for: project.id)
        projects[index] = project
    }

    /// Moves a project before another, or to the end.
    public mutating func moveProject(_ id: String, before other: String?) {
        let order = reordered(activeProjects.map(\.id), moving: [id], before: other)
        for (position, id) in order.enumerated() { edit(&projects, id) { $0.sortOrder = position } }
    }

    public mutating func deleteProject(_ id: String) {
        let gone = Set(items.filter { $0.projectID == id }.map(\.id))
        projects.removeAll { $0.id == id }
        lanes.removeAll { $0.projectID == id }
        tags.removeAll { $0.projectID == id }
        modules.removeAll { $0.projectID == id }
        cycles.removeAll { $0["project_id"] == id }
        retiredNumbers[id] = nil
        boardHistory.removeAll { $0.projectID == id }
        pins.removeAll { $0.projectID == id }
        remove(items: gone)
    }
}

// MARK: - Lanes, labels, modules

extension Library {
    @discardableResult
    public mutating func addLane(to projectID: String, name: String, status: Status = .doing) throws -> Lane {
        let name = try required(name, "lane")
        let existing = lanes(in: projectID)
        // New lanes go before the first Done lane, where the work still is.
        let before = status == .done ? nil : existing.first { $0.status == .done }?.id
        let lane = Lane(projectID: projectID, name: name, status: status, sortOrder: next(existing.map(\.sortOrder)))
        lanes.append(lane)
        moveLane(lane.id, before: before)
        return lane
    }

    /// Renames a lane or changes what it counts as; its items follow.
    public mutating func updateLane(_ id: String, name: String, status: Status) throws {
        let name = try required(name, "lane")
        edit(&lanes, id) { $0.name = name; $0.status = status }
        for index in items.indices where items[index].laneID == id { items[index].setStatus(status) }
    }

    public mutating func moveLane(_ id: String, before other: String?) {
        guard let lane = lane(id) else { return }
        let order = reordered(lanes(in: lane.projectID).map(\.id), moving: [id], before: other)
        for (position, id) in order.enumerated() { edit(&lanes, id) { $0.sortOrder = position } }
    }

    /// Deletes a lane; its items, archived ones too, go to the end of the lane before it, else the one after.
    public mutating func deleteLane(_ id: String) throws {
        guard let lane = lane(id) else { return }
        let all = lanes(in: lane.projectID)
        guard all.count > 1, let index = all.firstIndex(where: { $0.id == id }) else {
            throw BoardError("A board needs at least one lane.")
        }
        let target = all[index > 0 ? index - 1 : 1]
        move(items(inLane: id).map(\.id), toLane: target.id, before: nil)
        for index in items.indices where items[index].laneID == id {
            items[index].laneID = target.id
            items[index].setStatus(target.status)
        }
        lanes.removeAll { $0.id == id }
    }

    @discardableResult
    public mutating func addTag(to projectID: String, name: String, color: String) throws -> Tag {
        let name = try uniqueTagName(name, in: projectID)
        let tag = Tag(projectID: projectID, name: name, color: color, sortOrder: next(tags(in: projectID).map(\.sortOrder)))
        tags.append(tag)
        return tag
    }

    public mutating func update(_ tag: Tag) throws {
        let name = try uniqueTagName(tag.name, in: tag.projectID, except: tag.id)
        edit(&tags, tag.id) { $0.name = name; $0.color = tag.color }
    }

    public mutating func deleteTag(_ id: String) {
        tags.removeAll { $0.id == id }
        for index in items.indices { items[index].tagIDs.removeAll { $0 == id } }
    }

    @discardableResult
    public mutating func addModule(to projectID: String, name: String, description: String = "") throws -> Module {
        let module = Module(projectID: projectID, name: try required(name, "module"), description: description,
                            sortOrder: next(modules.filter { $0.projectID == projectID }.map(\.sortOrder)))
        modules.append(module)
        return module
    }

    public mutating func update(_ module: Module) throws {
        let name = try required(module.name, "module")
        edit(&modules, module.id) { $0 = module; $0.name = name }
    }

    public mutating func deleteModule(_ id: String) {
        modules.removeAll { $0.id == id }
        pins.removeAll { $0.itemID == id }
        for index in items.indices where items[index].moduleID == id { items[index].moduleID = nil }
    }

    private func uniqueTagName(_ name: String, in projectID: String, except id: String? = nil) throws -> String {
        let name = try required(name, "label")
        if tags(in: projectID).contains(where: { $0.id != id && $0.name.lowercased() == name.lowercased() }) {
            throw BoardError("This project already has a label called \(name).")
        }
        return name
    }
}

// MARK: - Items

extension Library {
    public enum Position: Sendable { case top, bottom }

    /// Adds `draft` to its lane, or to the project's first lane when it names none, and gives it the next number.
    @discardableResult
    public mutating func add(_ draft: WorkItem, at position: Position = .bottom) throws -> WorkItem {
        guard let lane = lane(draft.laneID) ?? lanes(in: draft.projectID).first, lane.projectID == draft.projectID else {
            throw BoardError("Choose a project for the item.")
        }
        var item = draft
        item.title = try required(draft.title, "item")
        item.laneID = lane.id
        item.setStatus(lane.status)
        item.number = max(highestNumber(in: item.projectID), retiredNumbers[item.projectID] ?? 0) + 1
        let first = items(inLane: lane.id).first?.id
        items.append(item)
        move([item.id], toLane: lane.id, before: position == .top ? first : nil, recording: false)
        history.append(Change(itemID: item.id, at: item.createdAt, field: "created", new: item.title, actor: actor))
        return self.item(item.id)!
    }

    /// Saves an edited item and writes what changed to its history.
    public mutating func update(_ edited: WorkItem) throws {
        guard let index = items.firstIndex(where: { $0.id == edited.id }) else { throw BoardError("That item is gone.") }
        let old = items[index]
        var new = edited
        new.title = try required(new.title, "item")
        // The lane, order, and number have their own rules; `move` is the way to change lanes.
        (new.laneID, new.sortOrder, new.number, new.status, new.completedAt) =
            (old.laneID, old.sortOrder, old.number, old.status, old.completedAt)
        items[index] = new

        record(old.id, "title", old.title, new.title)
        record(old.id, "notes", old.notes, new.notes)
        record(old.id, "type", old.kind.title, new.kind.title)
        record(old.id, "priority", old.priority.title, new.priority.title)
        record(old.id, "due date", old.due?.description ?? "", new.due?.description ?? "")
        record(old.id, "module", old.moduleID.flatMap(module)?.name ?? "", new.moduleID.flatMap(module)?.name ?? "")
        record(old.id, "labels", tagNames(old), tagNames(new))
        record(old.id, "link", old.links, new.links) { $0.title.isEmpty ? $0.url.absoluteString : "\($0.title) (\($0.url.absoluteString))" }
        record(old.id, "image", old.images, new.images, \.name)
        if edited.laneID != old.laneID { move([old.id], toLane: edited.laneID, before: nil) }
    }

    public mutating func add(_ link: WebLink, to id: String) throws {
        guard var item = item(id) else { throw BoardError("That item is gone.") }
        guard !item.links.contains(where: { $0.url == link.url }) else {
            throw BoardError("\(reference(item)) already has the link \(link.url.absoluteString).")
        }
        item.links.append(link)
        try update(item)
    }

    /// Changes a link's address or title.
    public mutating func update(_ link: WebLink, on id: String) throws {
        guard var item = item(id), let index = item.links.firstIndex(where: { $0.id == link.id }) else {
            throw BoardError("That link is gone.")
        }
        guard !item.links.contains(where: { $0.url == link.url && $0.id != link.id }) else {
            throw BoardError("\(reference(item)) already has the link \(link.url.absoluteString).")
        }
        item.links[index] = link
        try update(item)
    }

    /// Adds a picture whose file the store has saved.
    public mutating func add(_ picture: Picture, to id: String) throws {
        guard var item = item(id) else { throw BoardError("That item is gone.") }
        item.images.append(picture)
        try update(item)
    }

    /// Puts items in a lane, before another item or at the end. Changing lane changes status.
    public mutating func move(_ ids: [String], toLane laneID: String, before other: String?) {
        move(ids, toLane: laneID, before: other, recording: true)
    }

    private mutating func move(_ ids: [String], toLane laneID: String, before other: String?, recording: Bool) {
        guard let lane = lane(laneID) else { return }
        let ids = ids.filter { item($0)?.projectID == lane.projectID }
        let order = reordered(items(inLane: laneID).map(\.id), moving: ids, before: other)
        for (position, id) in order.enumerated() {
            let from = item(id)?.laneID
            edit(&items, id) {
                $0.laneID = laneID
                $0.sortOrder = position
                $0.setStatus(lane.status)
            }
            if recording, let from, from != laneID { record(id, "status", self.lane(from)?.name ?? "", lane.name) }
        }
    }

    /// Moves an item one lane left (-1) or right (+1), to the top.
    public mutating func shift(_ id: String, by step: Int) {
        guard let item = item(id) else { return }
        let all = lanes(in: item.projectID)
        guard let index = all.firstIndex(where: { $0.id == item.laneID }), all.indices.contains(index + step) else { return }
        moveToTop(id, ofLane: all[index + step].id)
    }

    /// Moves an item to the project's first Done lane.
    public mutating func complete(_ id: String) {
        guard let item = item(id), item.status != .done,
              let done = lanes(in: item.projectID).first(where: { $0.status == .done }) else { return }
        moveToTop(id, ofLane: done.id)
    }

    public mutating func moveToTop(_ id: String, ofLane laneID: String) {
        move([id], toLane: laneID, before: items(inLane: laneID).first { $0.id != id }?.id)
    }

    public mutating func setArchived(_ ids: Set<String>, _ archived: Bool) {
        for id in ids {
            guard let item = item(id), (item.archivedAt != nil) != archived else { continue }
            edit(&items, id) { $0.archivedAt = archived ? now() : nil }
            record(id, "archived", archived ? "" : "Archived", archived ? "Archived" : "")
            if !archived { move([id], toLane: item.laneID, before: nil, recording: false) }
        }
    }

    public mutating func delete(items ids: Set<String>) {
        for item in items where ids.contains(item.id) {
            retiredNumbers[item.projectID] = max(retiredNumbers[item.projectID] ?? 0, item.number)
        }
        remove(items: ids)
    }

    public mutating func togglePin(_ itemID: String) {
        guard let item = item(itemID) else { return }
        if isPinned(itemID) {
            pins.removeAll { $0.itemID == itemID }
        } else {
            let order = next(pins.filter { $0.projectID == item.projectID }.map(\.sortOrder))
            pins.append(Pin(id: newID(), projectID: item.projectID, kind: "task", itemID: itemID, sortOrder: order))
        }
    }

    private func highestNumber(in projectID: String) -> Int {
        items.lazy.filter { $0.projectID == projectID }.map(\.number).max() ?? 0
    }

    private mutating func remove(items ids: Set<String>) {
        items.removeAll { ids.contains($0.id) }
        history.removeAll { ids.contains($0.itemID) }
        pins.removeAll { ids.contains($0.itemID) }
        links.removeAll { ids.contains($0["source_item"] ?? "") || ids.contains($0["target_item"] ?? "") }
        outsideLinks.removeAll { ids.contains($0["task_id"] ?? "") }
    }

    private func tagNames(_ item: WorkItem) -> String {
        tags(in: item.projectID).filter { item.tagIDs.contains($0.id) }.map(\.name).joined(separator: ", ")
    }

    /// One entry for each thing added, changed, or taken off.
    private mutating func record<T: Identifiable>(_ id: String, _ field: String, _ old: [T], _ new: [T], _ name: (T) -> String) {
        for gone in old where !new.contains(where: { $0.id == gone.id }) { record(id, field, name(gone), "") }
        for thing in new { record(id, field, old.first { $0.id == thing.id }.map(name) ?? "", name(thing)) }
    }

    mutating func record(_ id: String, _ field: String, _ old: String, _ new: String) {
        guard old != new else { return }
        // Typing saves often; edits to the same text within ten minutes are one entry.
        if actor.isEmpty, field == "title" || field == "notes",
           let last = history.lastIndex(where: { $0.itemID == id }), history[last].field == field, history[last].actor.isEmpty,
           now() - history[last].at < 600_000 {
            history[last].new = new
            history[last].at = now()
            return
        }
        history.append(Change(itemID: id, field: field, old: old, new: new, actor: actor))
    }
}

// MARK: - Helpers

extension WorkItem {
    /// Entering Done stamps the completion time and ends an agent's claim; leaving it clears the time.
    mutating func setStatus(_ new: Status) {
        if new == .done { (agent, agentSession) = ("", "") }
        if new != .done { completedAt = nil } else if status != .done || completedAt == nil { completedAt = now() }
        status = new
    }
}

extension String {
    public var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func required(_ name: String, _ what: String) throws -> String {
    let name = name.trimmed
    if name.isEmpty { throw BoardError("Give the \(what) a name.") }
    return name
}

func next(_ orders: [Int]) -> Int { (orders.max() ?? -1) + 1 }

/// `ids` with `moving` lifted out and put back before `other`, or at the end.
func reordered(_ ids: [String], moving: [String], before other: String?) -> [String] {
    // Dropping a card before itself means before whatever followed it.
    var anchor = other
    if let other, moving.contains(other), let index = ids.firstIndex(of: other) {
        anchor = ids[index...].first { !moving.contains($0) }
    }
    var result = ids.filter { !moving.contains($0) }
    result.insert(contentsOf: moving, at: anchor.flatMap(result.firstIndex(of:)) ?? result.endIndex)
    return result
}

func edit<T: Identifiable>(_ list: inout [T], _ id: T.ID, _ change: (inout T) -> Void) {
    if let index = list.firstIndex(where: { $0.id == id }) { change(&list[index]) }
}

import Foundation

// What AI agents need on top of the app's own edits: their name in the history, and claims.
extension Library {
    /// Runs an agent's edits, which the history then shows as made by `actor`. Agents archive and never delete: an item or
    /// a project that is gone afterwards, whatever the edits were, is put back as archived. What the edits did to projects,
    /// lanes, labels and modules is added to the board history, which they can't otherwise touch.
    public mutating func acting<Value>(as actor: String, _ change: (inout Library) throws -> Value) rethrows -> Value {
        let before = self
        let actor = Self.recordedName(actor)
        self.actor = actor
        defer { self.actor = "" }
        let value = try change(&self)
        self.actor = actor
        archiveMissing(from: before)
        record(since: before)
        return value
    }

    /// What is put back goes first, so that `repair` leaves its keys and numbers as they were.
    private mutating func archiveMissing(from before: Library) {
        func missing<T: Identifiable>(_ old: [T], _ new: [T]) -> [T] where T.ID == String {
            let kept = Set(new.map(\.id))
            return old.filter { !kept.contains($0.id) }
        }
        let goneProjects = missing(before.projects, projects), goneItems = missing(before.items, items)
        guard !goneProjects.isEmpty || !goneItems.isEmpty else { return }

        let projectIDs = Set(goneProjects.map(\.id)), itemIDs = Set(goneItems.map(\.id))
        projects = goneProjects.map { var project = $0; project.archived = true; return project } + projects
        lanes = missing(before.lanes, lanes).filter { projectIDs.contains($0.projectID) } + lanes
        tags = missing(before.tags, tags).filter { projectIDs.contains($0.projectID) } + tags
        modules = missing(before.modules, modules).filter { projectIDs.contains($0.projectID) } + modules
        cycles = before.cycles.filter { projectIDs.contains($0["project_id"] ?? "") && !cycles.contains($0) } + cycles
        items = goneItems + items
        pins = missing(before.pins, pins).filter { projectIDs.contains($0.projectID) || itemIDs.contains($0.itemID) } + pins
        history = before.history.filter { itemIDs.contains($0.itemID) } + history.filter { !itemIDs.contains($0.itemID) }
        func touches(_ link: JSONValue) -> Bool {
            ["source_item", "target_item", "task_id"].contains { itemIDs.contains(link[$0] ?? "") }
        }
        links = before.links.filter { touches($0) && !links.contains($0) } + links
        outsideLinks = before.outsideLinks.filter { touches($0) && !outsideLinks.contains($0) } + outsideLinks
        repair()
        // The items of a project that was archived stay as they were in it, so restoring the project brings them back.
        setArchived(Set(goneItems.filter { !projectIDs.contains($0.projectID) }.map(\.id)), true)
    }

    /// Marks an item as being worked on by `agent` and moves it to the first In Progress lane if it isn't in one.
    public mutating func claim(_ id: String, by agent: String) throws {
        guard let item = item(id) else { throw BoardError("That item is gone.") }
        guard item.archivedAt == nil else { throw BoardError("\(reference(item)) is archived. Restore it first.") }
        guard item.status != .done else { throw BoardError("\(reference(item)) is done. Move it to another lane first.") }
        if item.status != .doing, let doing = lanes(in: item.projectID).first(where: { $0.status == .doing }) {
            moveToTop(id, ofLane: doing.id)
        }
        setAgent(id, Self.recordedName(agent))
    }

    /// Ends a claim. The item stays in its lane.
    public mutating func release(_ id: String) { setAgent(id, "") }

    private mutating func setAgent(_ id: String, _ agent: String) {
        guard let old = item(id)?.agent, old != agent else { return }
        edit(&items, id) {
            $0.agent = agent
            // A new id for each claim, so that whoever made one can tell it from a later one under the same name.
            $0.agentSession = agent.isEmpty ? "" : newID()
        }
        record(id, "agent", old, agent)
    }
}

/// Text someone is still typing, brought up to date with a save made elsewhere. `base` is the text they started from.
/// An addition at the end is kept along with the typing; for any other change to the same text, the typing wins.
public func mergeText(typed: String, base: String, saved: String) -> String {
    if typed == base { return saved }
    guard saved != base, saved != typed, saved.hasPrefix(base) else { return typed }
    let added = saved.dropFirst(base.count)
    return typed + (added.first?.isNewline == true || typed.last?.isNewline == true ? "" : "\n\n") + added
}

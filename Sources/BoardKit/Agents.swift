import Foundation

// What AI agents need on top of the app's own edits: their name in the history, and claims.
extension Library {
    /// Runs edits that the history then shows as made by `actor`.
    public mutating func acting<Value>(as actor: String, _ change: (inout Library) throws -> Value) rethrows -> Value {
        self.actor = actor
        defer { self.actor = "" }
        return try change(&self)
    }

    /// Marks an item as being worked on by `agent` and moves it to the first In Progress lane if it isn't in one.
    public mutating func claim(_ id: String, by agent: String) throws {
        guard let item = item(id) else { throw BoardError("That item is gone.") }
        guard item.archivedAt == nil else { throw BoardError("\(reference(item)) is archived. Restore it first.") }
        guard item.status != .done else { throw BoardError("\(reference(item)) is done. Move it to another lane first.") }
        if item.status != .doing, let doing = lanes(in: item.projectID).first(where: { $0.status == .doing }) {
            moveToTop(id, ofLane: doing.id)
        }
        setAgent(id, agent)
    }

    /// Ends a claim. The item stays in its lane.
    public mutating func release(_ id: String) { setAgent(id, "") }

    private mutating func setAgent(_ id: String, _ agent: String) {
        guard let old = item(id)?.agent, old != agent else { return }
        edit(&items, id) {
            $0.agent = agent
            $0.agentSession = agent.isEmpty ? "" : "working"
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

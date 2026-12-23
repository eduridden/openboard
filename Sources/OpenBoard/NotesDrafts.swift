import BoardKit

/// Notes typed and not yet saved, by item, held here so they outlive the inspector: it goes when the selection changes
/// or the data file can't be read. In memory only: quitting saves only what the open inspector can, so the rest is lost.
enum NotesDrafts {
    private static var held = HeldDrafts()

    /// The item's unsaved draft if there is one, else a new one. Changes nothing, so a view's initializer can call it.
    static func draft(for item: WorkItem) -> NotesDraft { held.draft(for: item) }

    /// Holds the draft while it is unsaved, and lets it go once it isn't.
    static func hold(_ draft: NotesDraft, for itemID: String) { held.hold(draft, for: itemID) }

    static func discards(of itemID: String) -> Int { held.discards(of: itemID) }

    static func discard(_ itemIDs: Set<String>) { held.discard(itemIDs) }

    static func current(_ draft: NotesDraft, for itemID: String, seen: Int, saved: String) -> NotesDraft {
        held.current(draft, for: itemID, seen: seen, saved: saved)
    }
}

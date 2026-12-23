/// Notes typed and not yet saved, by item. An import drops those of the items in its file, and counts each drop, so
/// that an editor still holding the old typing can tell and let go of it too.
public struct HeldDrafts: Sendable {
    private var held: [String: NotesDraft] = [:]
    private var dropped: [String: Int] = [:]

    public init() {}

    /// The item's unsaved draft if there is one, else a new one.
    public func draft(for item: WorkItem) -> NotesDraft {
        held[item.id] ?? NotesDraft(saved: item.notes)
    }

    /// Holds the draft while it is unsaved, and lets it go once it isn't.
    public mutating func hold(_ draft: NotesDraft, for itemID: String) {
        held[itemID] = draft.isUnsaved ? draft : nil
    }

    /// How many times the item's draft has been dropped.
    public func discards(of itemID: String) -> Int { dropped[itemID] ?? 0 }

    public mutating func discard(_ itemIDs: some Sequence<String>) {
        for id in itemIDs {
            held[id] = nil
            dropped[id, default: 0] += 1
        }
    }

    /// An editor's `draft`, or a fresh one of the `saved` notes if the item's was dropped since the editor counted `seen`.
    public func current(_ draft: NotesDraft, for itemID: String, seen: Int, saved: String) -> NotesDraft {
        discards(of: itemID) == seen ? draft : NotesDraft(saved: saved)
    }
}

import Foundation

/// The notes being typed for one item, and the saved notes that typing started from. A save that fails changes neither,
/// so nothing typed is lost.
public struct NotesDraft: Equatable, Sendable {
    /// What the editor shows.
    public var typed: String {
        didSet { if typed != oldValue { hasFailed = false } }
    }
    public private(set) var base: String
    /// Set when saving this text failed, so it isn't tried again, with another alert, each time the focus moves.
    private var hasFailed = false

    public init(saved: String) { (typed, base) = (saved, saved) }

    public var isUnsaved: Bool { typed != base }

    /// Brings in a save made elsewhere, keeping what is being typed.
    public mutating func takeIn(_ saved: String) {
        typed = mergeText(typed: typed, base: base, saved: saved)
        base = saved
    }

    /// Saves the typing to the item. `save` runs the change inside one locked edit and returns whether it was saved.
    /// The change merges with the item's newest notes, so what an agent added there meanwhile is kept.
    public mutating func commit(to id: String, save: (_ change: (inout Library) throws -> Void) -> Bool) {
        guard isUnsaved, !hasFailed else { return }
        let (typing, start) = (typed, base)
        var merged: String?
        let isSaved = save { library in
            guard var item = library.item(id) else { throw BoardError("That item is gone.") }
            let text = mergeText(typed: typing, base: start, saved: item.notes)
            if text != item.notes {
                item.notes = text
                try library.update(item)
            }
            merged = text
        }
        if isSaved, let merged {
            (typed, base) = (merged, merged)
        } else {
            hasFailed = true
        }
    }

    /// A box clicked in the formatted view while the typing is unsaved is ticked in the typing, which is then saved,
    /// also after a failed save. False, with nothing done, when nothing is unsaved: tick the saved notes then.
    public mutating func toggleUnsavedTask(
        line: Int, text: String, of id: String, save: (_ change: (inout Library) throws -> Void) -> Bool
    ) -> Bool {
        guard isUnsaved else { return false }
        typed = Markdown.togglingTask(line: line, text: text, in: typed)
        retry()
        commit(to: id, save: save)
        return true
    }

    /// Lets a failed save be tried again, for when the editor opens again.
    public mutating func retry() { hasFailed = false }
}

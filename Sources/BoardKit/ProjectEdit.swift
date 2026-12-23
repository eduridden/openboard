import Foundation

/// What a form holds while it is open, and the saved values it started from. Only what the user changed is written,
/// onto the newest project or item inside the locked edit, so what was saved meanwhile stays.

/// The Project Settings form. It writes the name, key, notes, icon and colors, and no other field of a project.
public struct ProjectEdit: Equatable, Sendable {
    /// What the form shows.
    public var draft: Project
    private var base: Project

    public init(_ project: Project) { (draft, base) = (project, project) }

    /// Brings in a save made elsewhere, keeping the fields that were changed here.
    public mutating func takeIn(_ saved: Project) {
        var next = saved
        applyTyped(to: &next)
        (draft, base) = (next, saved)
    }

    /// Saves the changed fields. `save` runs the change inside one locked edit and returns whether it was saved.
    /// A refused save puts the name and key back and saves the other fields at once: this may be the last save, on
    /// Done or quit.
    public mutating func commit(save: (_ change: (inout Library) throws -> Void) -> Bool) {
        guard draft != base, !write(save) else { return }
        let hadTypedThem = (draft.name, draft.key) != (base.name, base.key)
        (draft.name, draft.key) = (base.name, base.key)
        if hadTypedThem, draft != base { _ = write(save) }
    }

    private mutating func write(_ save: (_ change: (inout Library) throws -> Void) -> Bool) -> Bool {
        var saved: Project?
        let isSaved = save { library in
            guard let current = library.project(draft.id) else { throw BoardError("That project is gone.") }
            var next = current
            applyTyped(to: &next)
            if next != current { try library.update(next) }
            saved = library.project(next.id)
        }
        guard isSaved, let saved else { return false }
        (draft, base) = (saved, saved)
        return true
    }

    private func applyTyped(to project: inout Project) {
        func apply<Value: Equatable>(_ field: WritableKeyPath<Project, Value>) {
            if draft[keyPath: field] != base[keyPath: field] { project[keyPath: field] = draft[keyPath: field] }
        }
        apply(\.name)
        apply(\.key)
        apply(\.notes)
        apply(\.icon)
        apply(\.themeColors)
    }
}

/// An item's title as typed in the inspector. Notes have `NotesDraft`.
public struct TitleEdit: Equatable, Sendable {
    /// What the field shows.
    public var typed: String {
        didSet { if typed != oldValue { hasFailed = false } }
    }
    private var base: String
    /// Set when saving this text failed, so it isn't tried again, with another alert, each time the focus moves.
    private var hasFailed = false

    public init(saved: String) { (typed, base) = (saved, saved) }

    /// Spaces typed around a title that is already saved don't count: saving trims them.
    private var isUnsaved: Bool { typed != base && typed.trimmed != base }

    /// Brings in a save made elsewhere, keeping what is being typed.
    public mutating func takeIn(_ saved: String) {
        // Our own save coming back leaves the field alone, with any space still being typed.
        guard saved != base else { return }
        if !isUnsaved { typed = saved }
        base = saved
    }

    /// Saves a changed title. An empty one is never saved.
    public mutating func commit(to id: String, save: (_ change: (inout Library) throws -> Void) -> Bool) {
        let title = typed.trimmed
        guard isUnsaved, !title.isEmpty, !hasFailed else { return }
        let isSaved = save { library in
            guard var item = library.item(id) else { throw BoardError("That item is gone.") }
            item.title = title
            try library.update(item)
        }
        if isSaved {
            base = title
        } else {
            hasFailed = true
        }
    }

    /// Lets a failed save be tried again.
    public mutating func retry() { hasFailed = false }
}

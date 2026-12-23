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

/// The name of a lane, label or module as typed in Project Settings.
public struct NameEdit: Equatable, Sendable {
    /// What the field shows.
    public var typed: String
    private var base: String

    public init(saved: String) { (typed, base) = (saved, saved) }

    /// Spaces typed around a name that is already saved don't count: saving trims them.
    private var isUnsaved: Bool { typed != base && typed.trimmed != base }

    /// Brings in a save made elsewhere, keeping what is being typed.
    public mutating func takeIn(_ saved: String) {
        // Our own save coming back leaves the field alone, with any space still being typed.
        guard saved != base else { return }
        if !isUnsaved { typed = saved }
        base = saved
    }

    /// Saves a changed name. `save` runs `rename` inside one locked edit and returns whether it was saved.
    /// A refused name is put back.
    public mutating func commit(
        save: (_ change: (inout Library) throws -> Void) -> Bool,
        rename: (inout Library, String) throws -> Void
    ) {
        guard isUnsaved else { return }
        let name = typed.trimmed
        // `withoutActuallyEscaping` lets one borrowed closure run inside the other.
        let isSaved = withoutActuallyEscaping(rename) { rename in save { try rename(&$0, name) } }
        if isSaved { base = name }
        typed = base
    }
}

/// One field of a lane, label or module, as Project Settings changes it: the newest record is read inside the locked
/// edit and only that field is written. A record removed meanwhile is left removed.
extension Library {
    /// Items are left as they are: `updateLane` would set their status again, which ends claims in a Done lane.
    public mutating func renameLane(_ id: String, to name: String) throws {
        guard lane(id) != nil else { return }
        let name = try required(name, "lane")
        edit(&lanes, id) { $0.name = name }
    }

    /// Changes what a lane counts as; its items follow.
    public mutating func setStatus(_ status: Status, ofLane id: String) throws {
        guard let lane = lane(id), lane.status != status else { return }
        try updateLane(id, name: lane.name, status: status)
    }

    public mutating func renameTag(_ id: String, to name: String) throws {
        guard var tag = tags.first(where: { $0.id == id }) else { return }
        tag.name = name
        try update(tag)
    }

    public mutating func setColor(_ color: String, ofTag id: String) {
        edit(&tags, id) { $0.color = color }
    }

    public mutating func renameModule(_ id: String, to name: String) throws {
        guard module(id) != nil else { return }
        let name = try required(name, "module")
        edit(&modules, id) { $0.name = name }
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

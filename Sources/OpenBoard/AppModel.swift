import BoardKit
import SwiftUI
import UniformTypeIdentifiers

enum Destination: Hashable {
    case home, project(String)
}

enum Page: String, CaseIterable {
    case board, list, overview

    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .board: "rectangle.split.3x1"
        case .list: "list.bullet"
        case .overview: "chart.bar.xaxis"
        }
    }
}

enum Sheet: Identifiable, Hashable {
    case newItem(projectID: String, laneID: String?), newProject, project(String), archive(String)
    var id: Self { self }
}

struct Filter: Equatable {
    var kinds: Set<Kind> = []
    var priorities: Set<Priority> = []
    var tagIDs: Set<String> = []
    var moduleIDs: Set<String> = []

    var isActive: Bool { self != Filter() }

    func allows(_ item: WorkItem) -> Bool {
        (kinds.isEmpty || kinds.contains(item.kind))
            && (priorities.isEmpty || priorities.contains(item.priority))
            && (tagIDs.isEmpty || !tagIDs.isDisjoint(with: item.tagIDs))
            && (moduleIDs.isEmpty || item.moduleID.map(moduleIDs.contains) == true)
    }
}

struct PendingImport {
    let data: Data
    let preview: ImportPreview
    /// Asked a second time, because the board changed.
    var isAgain = false
}

struct DiscardedDrafts: Equatable {
    var ids: Set<String> = []
    /// Tells one import from the next, when both hold the same items.
    var count = 0
}

@Observable
final class AppModel {
    private(set) var library = Library()
    /// Set when the data file can't be read. Nothing is saved then, so the file stays as it was.
    private(set) var loadFailure: LoadFailure?

    var destination: Destination? = .home {
        didSet {
            guard destination != oldValue else { return }
            selection = []
            filter = Filter()
            search = ""
        }
    }
    var page = Page.board
    var selection: Set<String> = []
    var showsInspector = false
    var filter = Filter()
    var search = ""
    var sheet: Sheet?
    var showsPalette = false
    var isImporting = false
    var pendingDelete: Set<String>?
    var pendingProjectDelete: Project?
    var errorMessage: String?
    /// A chosen file waiting for the user's answer. Nothing of it has been written.
    var pendingImport: PendingImport?
    /// The items whose typed notes the last import dropped, for an inspector that has one of them open.
    private(set) var discardedDrafts = DiscardedDrafts()

    @ObservationIgnored var undoManager: UndoManager?
    @ObservationIgnored let store = Store.standard
    @ObservationIgnored private var snapshot = Store.Snapshot()

    init() {
        // Rule S1, before anything is read: the sample app never opens the real board.
        Self.refuseUnsafeSample()
        refresh()
        if let first = library.activeProjects.first { destination = .project(first.id) }
        Task.detached(priority: .background) { [store] in store.removeUnusedImages() }
        // Agents save to the same file, so look for a newer one every second. That only reads the file's date.
        Task {
            while true {
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(200))
                refresh()
            }
        }
    }

    /// Quits with a plain message if this is the sample app and its data folder is unsafe. The real app is unchanged.
    private static func refuseUnsafeSample() {
        let verdict = SampleGuard.check(bundleID: Bundle.main.bundleIdentifier,
                                        dataFolder: ProcessInfo.processInfo.environment["OPENBOARD_DATA"],
                                        realFolder: SampleGuard.realFolder)
        guard case .refused(let message) = verdict else { return }
        let alert = NSAlert()
        alert.messageText = "OpenBoard Sample cannot start"
        alert.informativeText = message
        // This runs before the app has finished starting, so it is brought forward, and the words are also logged.
        FileHandle.standardError.write(Data("OpenBoard Sample cannot start: \(message)\n".utf8))
        NSApplication.shared.activate()
        alert.runModal()
        exit(1)
    }

    var project: Project? {
        if case .project(let id) = destination { library.project(id) } else { nil }
    }

    var selectedItem: WorkItem? {
        selection.count == 1 ? selection.first.flatMap(library.item) : nil
    }

    // MARK: Editing

    /// Runs one edit on the newest data and saves it. If a rule refuses it, nothing changes and the reason is shown.
    @discardableResult
    func edit(_ name: String, _ change: (inout Library) throws -> Void) -> Bool {
        do {
            let (_, before, after) = try store.edit(known: snapshot, change)
            show(before)
            snapshot = after
            guard after.library != before else { return true }
            library = after.library
            tidy()
            registerUndo(name, from: after.library, to: before)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Undo and redo both put one whole library back in place of another.
    private func registerUndo(_ name: String, from current: Library, to old: Library) {
        undoManager?.registerUndo(withTarget: self) { model in
            model.edit(name) { library in
                guard library == current else { throw BoardError("An agent has changed the board since, so that can't be undone.") }
                library = old
            }
        }
        undoManager?.setActionName(name)
    }

    /// Picks up what an agent, or anything else, has saved.
    func refresh() {
        do {
            snapshot = try store.load(known: snapshot)
            if loadFailure != nil { loadFailure = nil }
            show(snapshot.library)
        } catch {
            let failure = LoadFailure(error)
            if loadFailure != failure { loadFailure = failure }
        }
    }

    /// Shows a library saved elsewhere. Undo would put back everything as it was before that save, so it starts over.
    private func show(_ saved: Library) {
        guard saved != library else { return }
        library = saved
        undoManager?.removeAllActions(withTarget: self)
        tidy()
    }

    /// Lets go of a selection or a project that is no longer there.
    private func tidy() {
        let kept = selection.filter { library.item($0) != nil }
        if kept != selection { selection = kept }
        if case .project(let id) = destination, library.project(id)?.archived != false { destination = .home }
    }

    // MARK: Items

    func open(_ item: WorkItem) {
        destination = .project(item.projectID)
        selection = [item.id]
        showsInspector = true
    }

    func newItem(inLane laneID: String? = nil) {
        guard let id = project?.id ?? library.activeProjects.first?.id else { return }
        sheet = .newItem(projectID: id, laneID: laneID)
    }

    func update(_ id: String, _ name: String, _ change: (inout WorkItem) -> Void) {
        edit(name) { library in
            guard var item = library.item(id) else { throw BoardError("That item is gone.") }
            change(&item)
            try library.update(item)
        }
    }

    /// Returns false, and says why, if the address or the edit is refused.
    @discardableResult
    func addLink(_ address: String, to id: String) -> Bool {
        edit("Add Link") { try $0.add(WebLink(address), to: id) }
    }

    func addImages(_ images: [DroppedImage], to id: String) {
        edit(images.count == 1 ? "Add Image" : "Add Images") { library in
            for image in images { try library.add(store.save(image: image.data, name: image.name), to: id) }
        }
    }

    func complete(_ ids: Set<String>) {
        edit("Mark as Done") { library in ids.forEach { library.complete($0) } }
    }

    func shift(_ ids: Set<String>, by step: Int) {
        edit("Move") { library in ids.forEach { library.shift($0, by: step) } }
    }

    func move(_ ids: Set<String>, toLane laneID: String) {
        edit("Move") { library in ids.forEach { library.moveToTop($0, ofLane: laneID) } }
    }

    func archive(_ ids: Set<String>) {
        edit("Archive") { $0.setArchived(ids, true) }
        selection.subtract(ids)
    }

    func requestDelete(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        if DeleteConfirmation.isAsked {
            pendingDelete = ids
        } else {
            delete(ids)
        }
    }

    func delete(_ ids: Set<String>) {
        edit(ids.count == 1 ? "Delete Item" : "Delete Items") { $0.delete(items: ids) }
    }

    func copyReferences(_ ids: Set<String>) {
        let text = ids.compactMap(library.item).map(library.reference).sorted().joined(separator: ", ")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// The project's items that pass the search field, the filter, and the Done window, in board order.
    func visibleItems(in project: Project) -> [WorkItem] {
        let days = UserDefaults.standard.object(forKey: Setting.doneDays) as? Int ?? Setting.defaultDoneDays
        let cutoff = days == 0 ? 0 : BoardKit.now() - Int64(days) * 86_400_000
        return library.items(in: project.id).filter {
            filter.allows($0) && library.matches($0, query: search) && ($0.completedAt ?? .max) >= cutoff
        }
    }

    // MARK: Files

    func importFile(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            // The preview is made against the board as it is now.
            refresh()
            let pending = try PendingImport(data: data, preview: ImportPreview(data: data, board: library))
            if pending.preview.needsConfirmation {
                pendingImport = pending
            } else {
                confirmImport(pending)
            }
        } catch let error as DecodingError {
            errorMessage = unreadableMessage(error)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Imports what the user chose. If the board has changed since they were asked, nothing is written and they are asked
    /// again.
    func confirmImport(_ pending: PendingImport) {
        var isOutOfDate = false
        let incoming = store.importing(pending.data, shown: pending.preview) { change in
            edit("Import") { library in
                do {
                    try change(&library)
                } catch let error as DecodingError {
                    throw BoardError(unreadableMessage(error))
                } catch let error as ImportPreview.Changed {
                    isOutOfDate = true
                    throw error
                }
            }
        }
        if isOutOfDate {
            askAgain(pending.data)
        } else if let incoming {
            let ids = Set(incoming.items.map(\.id))
            NotesDrafts.discard(ids)
            discardedDrafts = DiscardedDrafts(ids: ids, count: discardedDrafts.count + 1)
            if let first = incoming.activeProjects.first { destination = .project(first.id) }
        }
    }

    private func askAgain(_ data: Data) {
        // The question itself says why it is back, so no alert goes up over it.
        errorMessage = nil
        refresh()
        do {
            pendingImport = try PendingImport(data: data, preview: ImportPreview(data: data, board: library), isAgain: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func unreadableMessage(_ error: DecodingError) -> String {
        "That file couldn't be read as OpenBoard data. \(error.localizedDescription)"
    }

    func export(only project: Project? = nil) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(project?.name ?? "OpenBoard") \(Day.today).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var leftOut: [String] = []
            let data = try store.export(library, only: project?.id) { item, picture in
                leftOut.append("\(library.reference(item)) \(picture.name)")
            }
            try data.write(to: url, options: .atomic)
            if !leftOut.isEmpty { errorMessage = Store.leftOutMessage(leftOut) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

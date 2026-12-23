import Foundation
import Testing
@testable import BoardKit

private let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

/// A store two folders down, so that a file written outside it is still inside the tree that gets compared.
private struct NestedDesk {
    let root = FileManager.default.temporaryDirectory.appending(path: "gap-import-\(UUID().uuidString)", directoryHint: .isDirectory)
    let store: Store

    init() throws {
        store = Store(folder: root.appending(path: "a/data", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func tree() throws -> [String: Data] {
        var found: [String: Data] = [:]
        for name in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            found[name] = (try? Data(contentsOf: root.appending(path: name))) ?? Data()
        }
        return found
    }

    /// As the app imports: the file is read, images and all, inside the edit. Throws what the edit threw.
    func importing(_ export: Data, known: Store.Snapshot = Store.Snapshot()) throws {
        var refusal: (any Error)?
        // A file or board that can't be read gets the preview of an empty file; the import itself still refuses it.
        let board = (try? store.load().library) ?? Library()
        let shown = try (try? ImportPreview(data: export, board: board))
            ?? ImportPreview(data: Library().data(), board: board)
        _ = store.importing(export, shown: shown) { change in
            do {
                try store.edit(known: known, change)
            } catch {
                refusal = error
            }
            return refusal == nil
        }
        // A refusal here must be about the file or the board, never about the preview made above.
        #expect(!(refusal is ImportPreview.Changed))
        if let refusal { throw refusal }
    }
}

/// An export of one item with one image.
private func export(pictureID: String = newID()) throws -> Data {
    var library = Library()
    let project = try library.addProject(name: "Imported")
    let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
    let picture = Picture(id: pictureID, name: "shot", format: .png, createdAt: now())
    try library.add(picture, to: id)
    var link = try WebLink("example.com")
    link.createdAt = now()
    try library.add(link, to: id)
    return try library.data(version: BoardFile.exported, images: [picture.id: pixel])
}

@Suite struct ImportsThatAreRefused {
    /// The state of the board an import arrives at.
    enum Board: CaseIterable, Sendable { case damaged, newer }

    @Test(arguments: Board.allCases) func ontoABoardThatWillNotLoadWriteNothing(_ state: Board) throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        switch state {
        case .damaged: try Data("{ not json".utf8).write(to: desk.store.file)
        case .newer: try Library().data(version: BoardFile.current + 1).write(to: desk.store.file)
        }
        try FileManager.default.createDirectory(at: desk.store.backups, withIntermediateDirectories: true)
        try Data().write(to: desk.store.folder.appending(path: "Library.lock"))
        let data = try export(), before = try desk.tree()
        #expect(throws: (any Error).self) { try desk.importing(data) }
        #expect(try desk.tree() == before)
    }

    @Test func afterTheLoadedBoardVanishedWithNoTraceWriteNothing() throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        let known = try desk.store.edit { _ = try $0.addProject(name: "Mine") }.after
        try FileManager.default.removeItem(at: desk.store.file)
        let data = try export(), before = try desk.tree()
        #expect(throws: BoardError.self) { try desk.importing(data, known: known) }
        #expect(try desk.tree() == before)
    }

    @Test(arguments: ["../../escaped", "/escaped", "a/b", ""]) func anImageIdThatIsNotAUUIDWritesNoImage(id: String) throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        try desk.importing(export(pictureID: id))
        #expect(try desk.tree().keys.filter { $0.hasSuffix(".png") }.isEmpty)
        #expect(try desk.store.load().library.items.map(\.images) == [[]])
    }

    /// An id that is no UUID is not kept even when a file by that name is already among the images.
    @Test func anImageIdThatIsNotAUUIDIsNotTakenFromAFileThatIsThere() throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        try desk.store.edit { _ = try $0.addProject(name: "Mine") }
        try FileManager.default.createDirectory(at: desk.store.images, withIntermediateDirectories: true)
        try pixel.write(to: desk.store.images.appending(path: "planted.png"))
        try desk.importing(export(pictureID: "planted"))
        #expect(try desk.store.load().library.items.map(\.images) == [[]])
    }

    /// The app words the "couldn't be read" message from this type of error.
    @Test(arguments: ["{ not json", ""]) func aFileThatCannotBeReadWritesNothing(text: String) throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        try desk.store.edit { _ = try $0.addProject(name: "Mine") }
        let before = try desk.tree()
        #expect(throws: DecodingError.self) { try desk.importing(Data(text.utf8)) }
        #expect(try desk.tree() == before)
    }

    /// Readable, but not the shape of an export: it has a message of its own.
    @Test func aFileThatIsNoExportWritesNothing() throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        try desk.store.edit { _ = try $0.addProject(name: "Mine") }
        let before = try desk.tree()
        let error = #expect(throws: BoardError.self) { try desk.importing(Data(#"{"version": 14, "projects": 3}"#.utf8)) }
        #expect(error?.message == "This isn't an OpenBoard file.")
        #expect(try desk.tree() == before)
    }

    /// A number too large for a time is refused, not taken in.
    @Test func aTimeBeyondEveryNumberWritesNothing() throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        try desk.store.edit { _ = try $0.addProject(name: "Mine") }
        let text = String(decoding: try export(), as: UTF8.self)
            .replacingOccurrences(of: "\"created_at\" : [0-9]+", with: "\"created_at\" : 1e30", options: .regularExpression)
        let before = try desk.tree()
        #expect(throws: (any Error).self) { try desk.importing(Data(text.utf8)) }
        #expect(try desk.tree() == before)
    }
}

@Suite struct ImportingTimesFromRawText {
    @Test(arguments: [("-9223372036854775808", Int64(0)), ("9223372036854775807", 253_402_000_000_000)])
    func areKeptInRangeAndStayEditable(written: String, kept: Int64) throws {
        let desk = try NestedDesk()
        defer { desk.remove() }
        var text = String(decoding: try export(), as: UTF8.self)
        for key in ["created_at", "at", "exported_at"] {
            text = text.replacingOccurrences(of: "\"\(key)\" : [0-9]+", with: "\"\(key)\" : \(written)", options: .regularExpression)
        }
        #expect(text.contains(written))
        try desk.importing(Data(text.utf8))
        var library = try desk.store.load().library
        let item = try #require(library.items.first)
        #expect(item.createdAt == kept)
        #expect(item.links.map(\.createdAt) == [kept])
        #expect(item.images.map(\.createdAt) == [kept])
        #expect(library.history.allSatisfy { $0.at == kept })
        var edited = item
        (edited.title, edited.notes) = ("Two", "Notes")
        try library.update(edited)
        #expect(try Library(data: library.data()) == library)
    }
}

/// One item on a saved board, and the forms the app keeps open over it.
private struct OpenForms {
    let desk: NestedDesk
    let projectID: String
    let itemID: String

    init() throws {
        desk = try NestedDesk()
        (projectID, itemID) = try desk.store.edit { library in
            let project = try library.addProject(name: "Forms")
            var item = WorkItem(projectID: project.id, title: "Item")
            item.notes = "first"
            return (project.id, try library.add(item).id)
        }.value
    }

    var library: Library { get throws { try desk.store.load().library } }
    var item: WorkItem { get throws { try #require(library.item(itemID)) } }

    func save(_ change: (inout Library) throws -> Void) -> Bool { (try? desk.store.edit(change)) != nil }

    /// An agent claims the item, gives it a priority, rewrites one text field and archives it.
    func agentBusy(_ rewrite: WritableKeyPath<WorkItem, String>) throws {
        try desk.store.edit { library in
            try library.acting(as: "claude-code") { library in
                try library.claim(itemID, by: "claude-code")
                var item = try #require(library.item(itemID))
                item.priority = .high
                item[keyPath: rewrite] = "theirs"
                try library.update(item)
                library.setArchived([itemID], true)
            }
        }
    }
}

@Suite struct TypingOverWhatAnAgentDidMeanwhile {
    @Test func aTitleIsTheOnlyFieldWritten() throws {
        let forms = try OpenForms()
        defer { forms.desk.remove() }
        var title = TitleEdit(saved: try forms.item.title)
        try forms.agentBusy(\.notes)
        var expected = try forms.item
        expected.title = "Mine"

        title.typed = "Mine"
        title.commit(to: forms.itemID, save: forms.save)

        #expect(try forms.item == expected)
    }

    @Test func notesAreTheOnlyFieldWritten() throws {
        let forms = try OpenForms()
        defer { forms.desk.remove() }
        var notes = NotesDraft(saved: try forms.item.notes)
        try forms.agentBusy(\.title)
        var expected = try forms.item
        expected.notes = "mine"

        notes.typed = "mine"
        notes.commit(to: forms.itemID, save: forms.save)

        #expect(try forms.item == expected)
    }

    @Test func anItemThatIsGoneIsNotMadeAgain() throws {
        let forms = try OpenForms()
        defer { forms.desk.remove() }
        var title = TitleEdit(saved: "Item"), notes = NotesDraft(saved: "first")
        var project = ProjectEdit(try #require(forms.library.project(forms.projectID)))
        try forms.desk.store.edit { $0.deleteProject(forms.projectID) }
        let bytes = try Data(contentsOf: forms.desk.store.file)

        (title.typed, notes.typed, project.draft.name) = ("Mine", "mine", "Renamed")
        title.commit(to: forms.itemID, save: forms.save)
        notes.commit(to: forms.itemID, save: forms.save)
        project.commit(save: forms.save)

        #expect(try Data(contentsOf: forms.desk.store.file) == bytes)
    }

    /// The fields Project Settings offers.
    enum Field: CaseIterable, Sendable { case name, key, notes, icon, colors }

    @Test(arguments: Field.allCases) func eachProjectFieldLeavesAnAgentsArchiveAndTheOrderAlone(_ field: Field) throws {
        let forms = try OpenForms()
        defer { forms.desk.remove() }
        var edit = ProjectEdit(try #require(forms.library.project(forms.projectID)))
        try forms.desk.store.edit { library in
            try library.acting(as: "claude-code") { library in
                var project = try #require(library.project(forms.projectID))
                project.archived = true
                try library.update(project)
            }
            library.projects[0].sortOrder = 5
        }
        var expected = try #require(forms.library.project(forms.projectID))
        switch field {
        case .name: (edit.draft.name, expected.name) = ("Renamed", "Renamed")
        case .key: (edit.draft.key, expected.key) = ("NEW", "NEW")
        case .notes: (edit.draft.notes, expected.notes) = ("About", "About")
        case .icon: (edit.draft.icon, expected.icon) = ("star", "star")
        case .colors: (edit.draft.themeColors, expected.themeColors) = (["#112233"], ["#112233"])
        }

        edit.commit(save: forms.save)

        #expect(try forms.library.project(forms.projectID) == expected)
    }
}

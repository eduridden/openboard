import Foundation
import Testing
@testable import BoardKit

/// One item on a board in a temporary folder, saved and read through `Store`, as the app does it.
private struct NotesDesk {
    let store: Store
    let id: String

    init(notes: String) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "notes-draft-\(UUID().uuidString)", directoryHint: .isDirectory)
        store = Store(folder: folder)
        id = try store.edit { library in
            let project = try library.addProject(name: "Sample")
            var item = WorkItem(projectID: project.id, title: "Item")
            item.notes = notes
            return try library.add(item).id
        }.value
    }

    func cleanUp() {
        unlock()
        try? FileManager.default.removeItem(at: store.folder)
    }

    /// The folder can't be written, so the change runs and then the save fails. This does nothing for root.
    func lock() throws {
        try #require(getuid() != 0)
        try permissions(0o555)
    }

    func unlock() { try? permissions(0o755) }

    private func permissions(_ mode: Int) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: store.folder.path)
    }

    var saved: String {
        get throws { try #require(try store.load().library.item(id)).notes }
    }

    var bytes: Data {
        get throws { try Data(contentsOf: store.file) }
    }

    /// The same shape as `AppModel.edit`: true when the change was saved.
    func save(_ change: (inout Library) throws -> Void) -> Bool {
        do {
            try store.edit(change)
            return true
        } catch {
            return false
        }
    }

    func agentWrites(_ notes: (String) -> String) throws {
        try store.edit { library in
            try library.acting(as: "test agent") { library in
                var item = try #require(library.item(id))
                item.notes = notes(item.notes)
                try library.update(item)
            }
        }
    }
}

@Suite struct NotesDrafting {
    @Test func aNewDraftHasNothingToSave() throws {
        var draft = NotesDraft(saved: "start")
        #expect(!draft.isUnsaved)
        var calls = 0
        draft.commit(to: "item") { _ in calls += 1; return true }
        #expect(calls == 0)
    }

    @Test func aFailedSaveMovesNothingAndALaterSaveStoresTheTyping() throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "start and more"
        try desk.lock()
        let before = try desk.bytes
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.bytes == before)
        #expect(draft.typed == "start and more")
        #expect(draft.base == "start")
        #expect(draft.isUnsaved)

        desk.unlock()
        draft.retry()
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.saved == "start and more")
        #expect(draft.typed == "start and more")
        #expect(draft.base == "start and more")
        #expect(!draft.isUnsaved)
    }

    @Test func anAgentsUnseenNoteIsKeptWithTheTyping() throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "start mine"
        try desk.agentWrites { $0 + "\n\nagent note" }
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.saved == "start mine\n\nagent note")
        #expect(draft.typed == "start mine\n\nagent note")
        #expect(draft.base == draft.typed)
    }

    @Test(arguments: [false, true])
    func afterAFailedSaveTheAgentsNoteIsSavedExactlyOnce(takenIn: Bool) throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "start mine"
        try desk.agentWrites { $0 + "\n\nagent note" }
        try desk.lock()
        draft.commit(to: desk.id, save: desk.save)
        #expect(draft.typed == "start mine")
        #expect(draft.base == "start")

        desk.unlock()
        // The editor takes in the agent's note when it sees it; a retry can also come first.
        if takenIn { draft.takeIn(try desk.saved) }
        draft.retry()
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.saved == "start mine\n\nagent note")
    }

    @Test func anAgentsRewriteLosesToTheLaterTyping() throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "start mine"
        try desk.agentWrites { _ in "rewritten" }
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.saved == "start mine")
    }

    @Test func aFailedTextIsNotTriedAgainUntilItChangesOrIsRetried() {
        var draft = NotesDraft(saved: "start")
        draft.typed = "one"
        var calls = 0
        let fail: ((inout Library) throws -> Void) -> Bool = { _ in calls += 1; return false }
        draft.commit(to: "item", save: fail)
        draft.commit(to: "item", save: fail)
        #expect(calls == 1)

        draft.typed = "one"  // The editor writing back the same text is not a change.
        draft.commit(to: "item", save: fail)
        #expect(calls == 1)

        draft.typed = "two"
        draft.commit(to: "item", save: fail)
        #expect(calls == 2)

        draft.retry()
        draft.commit(to: "item", save: fail)
        #expect(calls == 3)
    }

    @Test func anItemThatIsGoneKeepsTheTyping() throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "mine"
        draft.commit(to: "no such item", save: desk.save)
        #expect(draft.typed == "mine")
        #expect(draft.base == "start")
    }

    @Test func typingThatMatchesTheSavedNotesDoesNotTouchTheItem() throws {
        let desk = try NotesDesk(notes: "start")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "start")
        draft.typed = "same"
        try desk.agentWrites { _ in "same" }
        let before = try desk.bytes
        draft.commit(to: desk.id, save: desk.save)
        #expect(try desk.bytes == before)
        #expect(!draft.isUnsaved)
    }

    /// The formatted view shows the typing, so after a failed save the box clicked there is in the typing only.
    @Test func aTickAfterAFailedSaveTicksTheTypingAndSavesIt() throws {
        let desk = try NotesDesk(notes: "- [ ] a")
        defer { desk.cleanUp() }
        var draft = NotesDraft(saved: "- [ ] a")
        draft.typed = "- [ ] a\n- [ ] b"
        try desk.lock()
        draft.commit(to: desk.id, save: desk.save)

        desk.unlock()
        let isTicked = draft.toggleUnsavedTask(line: 1, text: "b", of: desk.id, save: desk.save)
        #expect(isTicked)
        #expect(try desk.saved == "- [ ] a\n- [x] b")
        #expect(draft.typed == "- [ ] a\n- [x] b")
        #expect(!draft.isUnsaved)
    }

    @Test func aTickThatCantBeSavedIsKeptAndTheNextOneTriesAgain() {
        var draft = NotesDraft(saved: "")
        draft.typed = "- [ ] b"
        var calls = 0
        let fail: ((inout Library) throws -> Void) -> Bool = { _ in calls += 1; return false }
        draft.commit(to: "item", save: fail)

        let first = draft.toggleUnsavedTask(line: 0, text: "b", of: "item", save: fail)
        #expect(first && draft.typed == "- [x] b" && draft.isUnsaved)
        // A line that no longer says that is left alone, and the typing is still saved again.
        let second = draft.toggleUnsavedTask(line: 0, text: "other", of: "item", save: fail)
        #expect(second && draft.typed == "- [x] b")
        #expect(calls == 3)
    }

    @Test func aTickWithNothingUnsavedIsLeftToTheSavedNotes() {
        var draft = NotesDraft(saved: "- [ ] a")
        var calls = 0
        let isTicked = draft.toggleUnsavedTask(line: 0, text: "a", of: "item") { _ in calls += 1; return true }
        #expect(!isTicked)
        #expect(draft == NotesDraft(saved: "- [ ] a"))
        #expect(calls == 0)
    }

    @Test func takingInASaveMadeElsewhere() {
        var untouched = NotesDraft(saved: "start")
        untouched.takeIn("new")
        #expect(untouched.typed == "new")
        #expect(!untouched.isUnsaved)

        var typing = NotesDraft(saved: "start")
        typing.typed = "start mine"
        typing.takeIn("start\n\nadded")
        #expect(typing.typed == "start mine\n\nadded")
        #expect(typing.base == "start\n\nadded")
    }
}

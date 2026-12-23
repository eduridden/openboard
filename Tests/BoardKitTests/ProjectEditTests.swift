import Foundation
import Testing
@testable import BoardKit

/// One project with one item on a board in a temporary folder, saved and read through `Store`, as the app does it.
private struct FormDesk {
    let store: Store
    let projectID: String
    let itemID: String

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "project-edit-\(UUID().uuidString)", directoryHint: .isDirectory)
        store = Store(folder: folder)
        (projectID, itemID) = try store.edit { library in
            let project = try library.addProject(name: "Sample")
            var item = WorkItem(projectID: project.id, title: "Item")
            item.notes = "first"
            return (project.id, try library.add(item).id)
        }.value
    }

    func cleanUp() { try? FileManager.default.removeItem(at: store.folder) }

    var project: Project {
        get throws { try #require(try store.load().library.project(projectID)) }
    }

    var item: WorkItem {
        get throws { try #require(try store.load().library.item(itemID)) }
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

    /// A save made elsewhere while the form is open: an agent, an undo, an import.
    func elsewhere(_ change: (inout Project) -> Void) throws {
        try store.edit { library in
            let index = try #require(library.projects.firstIndex { $0.id == projectID })
            change(&library.projects[index])
        }
    }

    func agentRenames(_ title: String) throws {
        try store.edit { library in
            try library.acting(as: "test agent") { library in
                var item = try #require(library.item(itemID))
                item.title = title
                try library.update(item)
            }
        }
    }
}

struct ProjectEditTests {
    @Test func savingAChangedFieldKeepsAnArchiveMadeMeanwhile() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        try desk.elsewhere { $0.archived = true }

        edit.draft.icon = "star"
        edit.commit(save: desk.save)

        #expect(try desk.project.archived)
        #expect(try desk.project.icon == "star")
    }

    /// The path the app usually takes: the archive shows in the open sheet before anything is saved.
    @Test func anArchiveTakenInStaysThroughLaterSaves() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        edit.draft.notes = "About this"
        try desk.elsewhere { $0.archived = true }

        edit.takeIn(try desk.project)
        edit.commit(save: desk.save)

        #expect(try desk.project.archived)
        #expect(try desk.project.notes == "About this")
        let before = try desk.bytes
        edit.commit(save: desk.save)
        #expect(try desk.bytes == before)
    }

    @Test func closingWithNothingTypedWritesNothing() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        try desk.elsewhere { $0.archived = true }
        let before = try desk.bytes

        edit.commit(save: desk.save)

        #expect(try desk.bytes == before)
    }

    @Test func onlyTheTypedFieldIsWritten() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        let createdAt = try desk.project.createdAt
        try desk.elsewhere {
            $0.name = "Renamed"
            $0.icon = "bolt"
            $0.themeColors = ["#112233"]
            $0.sortOrder = 7
        }

        edit.draft.notes = "About this"
        edit.commit(save: desk.save)

        let saved = try desk.project
        #expect(saved.notes == "About this")
        #expect(saved.name == "Renamed")
        #expect(saved.icon == "bolt")
        #expect(saved.themeColors == ["#112233"])
        #expect(saved.sortOrder == 7)
        #expect(saved.createdAt == createdAt)
    }

    @Test func theFieldsTheFormDoesNotOfferAreNeverWritten() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        let before = try desk.project

        edit.draft.archived = true
        edit.draft.sortOrder = 9
        edit.draft.createdAt = 1
        edit.draft.name = "Typed"
        edit.commit(save: desk.save)

        let saved = try desk.project
        #expect(saved.name == "Typed")
        #expect(!saved.archived)
        #expect(saved.sortOrder == before.sortOrder)
        #expect(saved.createdAt == before.createdAt)
    }

    @Test func theBaselineMovesAfterEachSave() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        edit.draft.name = "  Typed  "
        edit.draft.key = "abc"
        edit.commit(save: desk.save)
        #expect(edit.draft.name == "Typed")
        #expect(edit.draft.key == "ABC")

        try desk.elsewhere { ($0.name, $0.key) = ("Later", "LAT") }
        let before = try desk.bytes
        edit.commit(save: desk.save)

        #expect(try desk.bytes == before)
    }

    /// The save may be the last one, on Done or quit, so what was not refused goes to the file at once.
    @Test func aRefusedNameIsPutBackAndTheOtherFieldsAreSaved() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        var expected = try desk.project

        edit.draft.name = "   "
        edit.draft.key = "NEW"
        edit.draft.notes = "kept"
        expected.notes = "kept"
        edit.commit(save: desk.save)

        #expect(try desk.project == expected)
        #expect(edit.draft == expected)
    }

    @Test func aRefusedNameAloneWritesNothingAndIsTriedOnce() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        let before = try desk.bytes
        var tries = 0

        edit.draft.name = "   "
        edit.commit { change in
            tries += 1
            return desk.save(change)
        }

        #expect(tries == 1)
        #expect(try desk.bytes == before)
        #expect(try edit.draft == desk.project)
    }

    /// A fault that is not about the name or key is not tried a second time.
    @Test func aFailedSaveOfOtherFieldsIsTriedOnce() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        var tries = 0

        edit.draft.notes = "kept"
        edit.commit { _ in
            tries += 1
            return false
        }

        #expect(tries == 1)
        #expect(edit.draft.notes == "kept")
    }

    @Test func aSaveMadeElsewhereShowsInTheFieldsNotTyped() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var edit = ProjectEdit(try desk.project)
        edit.draft.notes = "typing"
        try desk.elsewhere { ($0.name, $0.notes) = ("Renamed", "theirs") }

        edit.takeIn(try desk.project)

        #expect(edit.draft.name == "Renamed")
        #expect(edit.draft.notes == "typing")
    }
}

struct TitleEditTests {
    @Test func anUntouchedTitleLeavesAnAgentsRenameAlone() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var title = TitleEdit(saved: try desk.item.title)
        try desk.agentRenames("Agent's title")
        let before = try desk.bytes

        title.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.bytes == before)
    }

    @Test func untouchedNotesLeaveAnAgentsNotesAlone() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var notes = NotesDraft(saved: try desk.item.notes)
        try desk.store.edit { library in
            try library.acting(as: "test agent") { library in
                var item = try #require(library.item(desk.itemID))
                item.notes = "theirs"
                try library.update(item)
            }
        }
        let before = try desk.bytes

        notes.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.bytes == before)
    }

    @Test func aTypedTitleIsSaved() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var title = TitleEdit(saved: try desk.item.title)
        try desk.agentRenames("Agent's title")

        title.typed = "Mine"
        title.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.item.title == "Mine")
        #expect(try desk.item.notes == "first")
    }

    @Test func theBaselineMovesAfterEachSave() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var title = TitleEdit(saved: try desk.item.title)
        title.typed = "Mine "
        title.commit(to: desk.itemID, save: desk.save)
        // The saved form coming back to the view leaves the space still being typed.
        title.takeIn(try desk.item.title)
        #expect(title.typed == "Mine ")

        try desk.agentRenames("Agent's title")
        title.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.item.title == "Agent's title")
        title.takeIn(try desk.item.title)
        #expect(title.typed == "Agent's title")
    }

    /// An imported file can hold a title with spaces around it, which `update` would trim.
    @Test func anUntouchedTitleWithSpacesAroundItIsNotWritten() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        try desk.store.edit { library in
            let index = try #require(library.items.firstIndex { $0.id == desk.itemID })
            library.items[index].title = " Item "
        }
        var title = TitleEdit(saved: try desk.item.title)
        let before = try desk.bytes

        title.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.bytes == before)
    }

    @Test func anEmptyTitleIsNotSaved() throws {
        let desk = try FormDesk()
        defer { desk.cleanUp() }
        var title = TitleEdit(saved: try desk.item.title)
        let before = try desk.bytes

        title.typed = "  "
        title.commit(to: desk.itemID, save: desk.save)

        #expect(try desk.bytes == before)
    }

    @Test func aFailedSaveWaitsForARetryOrMoreTyping() {
        var title = TitleEdit(saved: "Item")
        var tries = 0
        let fail: ((inout Library) throws -> Void) -> Bool = { _ in
            tries += 1
            return false
        }
        title.typed = "Mine"
        title.commit(to: "id", save: fail)
        title.commit(to: "id", save: fail)
        #expect(tries == 1)

        title.retry()
        title.commit(to: "id", save: fail)
        #expect(tries == 2)

        title.typed = "Mine too"
        title.commit(to: "id", save: fail)
        #expect(tries == 3)
    }
}

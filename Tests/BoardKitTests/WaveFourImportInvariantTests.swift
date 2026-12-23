import Foundation
import Testing
@testable import BoardKit

/// Wave 4 test engineer: whatever file is imported, the board that results is one the app itself could have saved,
/// and nothing the user had that the file does not replace is lost.

private func emptyStore() -> Store {
    Store(folder: FileManager.default.temporaryDirectory.appending(path: "import-invariant-\(UUID().uuidString)"))
}

@discardableResult
private func importFile(_ data: Data, into store: Store) throws -> Library? {
    let preview = try ImportPreview(data: data, board: store.load().library)
    var refusal: (any Error)?
    let incoming = store.importing(data, shown: preview) { change in
        do { try store.edit(change) } catch { refusal = error }
        return refusal == nil
    }
    if let refusal { throw refusal }
    return incoming
}

/// Two copies of one board that each went on alone: the same project, and each an item with the same number.
private struct Diverged {
    let mine: Store
    let projectID: String
    let sharedID: String
    let theirData: Data
    let theirItem: String
    let myItem: String

    init() throws {
        mine = emptyStore()
        let made = try mine.edit { library -> (String, String) in
            let project = try library.addProject(name: "Site", key: "SIT")
            return (project.id, try library.add(WorkItem(projectID: project.id, title: "Shared")).id)
        }.value
        (projectID, sharedID) = made
        var theirs = try mine.load().library
        theirItem = try theirs.add(WorkItem(projectID: projectID, title: "Theirs, number 2")).id
        theirData = try theirs.data(version: BoardFile.exported)
        myItem = try mine.edit { try $0.add(WorkItem(projectID: made.0, title: "Mine, number 2")).id }.value
    }

    func remove() { try? FileManager.default.removeItem(at: mine.folder) }
}

@Suite struct ABoardThatCameFromTheSameOriginButWentOnAlone {
    @Test func bothItemsSurviveWithReferencesOfTheirOwn() throws {
        let boards = try Diverged()
        defer { boards.remove() }
        try importFile(boards.theirData, into: boards.mine)
        let after = try boards.mine.load().library

        #expect(after.item(boards.theirItem)?.title == "Theirs, number 2")
        #expect(after.item(boards.myItem)?.title == "Mine, number 2")
        // Two items must not share one reference, or an agent's SIT-2 is either of them.
        let references = after.items.map(after.reference)
        #expect(Set(references).count == references.count, "\(references)")
    }

    @Test func theResultIsWhatTheAppWouldHaveSavedAndLoadedAgain() throws {
        let boards = try Diverged()
        defer { boards.remove() }
        try importFile(boards.theirData, into: boards.mine)
        let after = try boards.mine.load().library
        #expect(try Library(data: after.data()) == after)
    }

    @Test func theNumbersOfWhatTheBoardHasAreNotChanged() throws {
        let boards = try Diverged()
        defer { boards.remove() }
        let before = try boards.mine.load().library
        try importFile(boards.theirData, into: boards.mine)
        let after = try boards.mine.load().library
        for item in before.items where item.id != boards.sharedID {
            #expect(after.item(item.id)?.number == item.number, "the board's own item was renumbered")
        }
    }
}

@Suite struct AFileThatMovesAnItemToAnotherProject {
    /// The same item id in a project the board does not have yet.
    @Test func theItemMovesAndNothingIsLeftBehindOrDoubled() throws {
        let store = emptyStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let (site, itemID) = try store.edit { library -> (String, String) in
            let project = try library.addProject(name: "Site", key: "SIT")
            return (project.id, try library.add(WorkItem(projectID: project.id, title: "Wanderer")).id)
        }.value
        var other = Library()
        let docs = try other.addProject(name: "Docs", key: "DOC")
        var moved = WorkItem(projectID: docs.id, title: "Wanderer, moved")
        moved.id = itemID
        try other.add(moved)

        try importFile(other.data(version: BoardFile.exported), into: store)
        let after = try store.load().library

        #expect(after.items.filter { $0.id == itemID }.count == 1)
        #expect(after.item(itemID)?.projectID == docs.id)
        #expect(after.project(site) != nil)
        #expect(try Library(data: after.data()) == after)
    }

    @Test func thePreviewNamesItAsReplacedBeforeAnythingIsDone() throws {
        let store = emptyStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let itemID = try store.edit { library -> String in
            let project = try library.addProject(name: "Site", key: "SIT")
            return try library.add(WorkItem(projectID: project.id, title: "Wanderer")).id
        }.value
        var other = Library()
        let docs = try other.addProject(name: "Docs", key: "DOC")
        var moved = WorkItem(projectID: docs.id, title: "Wanderer, moved")
        moved.id = itemID
        try other.add(moved)
        let preview = try ImportPreview(data: other.data(version: BoardFile.exported), board: store.load().library)
        #expect(preview.needsConfirmation)
        #expect(preview.replaced.count == 1)
    }
}

@Suite struct ARefusedImportLeavesNoTrace {
    /// Not a file of ours at all, and one from a newer OpenBoard: nothing is made in a new folder, and nothing changes
    /// in a board that is there.
    @Test(arguments: ["not json", "{}", #"{"format":"openboard","version":9999,"projects":[],"tasks":[]}"#])
    func nothingIsWritten(_ text: String) throws {
        let store = emptyStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try store.edit { _ = try $0.addProject(name: "Site", key: "SIT") }
        let bytes = try Data(contentsOf: store.file)
        let names = try FileManager.default.contentsOfDirectory(atPath: store.folder.path).sorted()
        #expect(throws: (any Error).self) { try ImportPreview(data: Data(text.utf8), board: Library()) }
        #expect(try Data(contentsOf: store.file) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.folder.path).sorted() == names)
    }

    @Test func choosingAFileForANewFolderMakesNoFolder() throws {
        let store = emptyStore()
        var other = Library()
        _ = try other.addProject(name: "Site", key: "SIT")
        let data = try other.data(version: BoardFile.exported)
        // What the app does at the choosing: decode and compare, against an empty board, with no store involved.
        _ = try ImportPreview(data: data, board: (try? store.load().library) ?? Library())
        #expect(!FileManager.default.fileExists(atPath: store.folder.path))
        // And a start after that finds no trace of a board, so it opens an empty one rather than refusing.
        #expect(try store.load().library.projects.isEmpty)
    }
}

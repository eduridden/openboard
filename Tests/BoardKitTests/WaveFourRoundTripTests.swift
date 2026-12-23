import Foundation
import Testing
@testable import BoardKit

/// Wave 4 test engineer: a board is exported and imported again, into the same board and into an empty one, and
/// nothing that should arrive is lost: items, history, links, images, pins, cycles, retired numbers, agent records.

private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

/// A board in a temporary folder, filled with one of everything the file keeps.
private struct Rich {
    let store: Store
    let site: String
    let docs: String
    let first: String
    let second: String
    let docsItem: String
    let picture: Picture

    init() throws {
        store = Store(folder: FileManager.default.temporaryDirectory.appending(path: "round-trip-\(UUID().uuidString)"))
        // The board is made first: an image file with no board is taken for what is left of a lost one.
        let projects = try store.edit { library -> [Project] in
            [try library.addProject(name: "Site", key: "SIT"), try library.addProject(name: "Docs", key: "DOC")]
        }.value
        picture = try store.save(image: png, name: "shot")
        let picture = picture
        let ids = try store.edit { library -> [String] in
            let (site, docs) = (projects[0], projects[1])
            try library.addLane(to: site.id, name: "Review")
            let tag = try library.addTag(to: site.id, name: "ui", color: "red")
            let module = try library.addModule(to: site.id, name: "Launch")
            var one = WorkItem(projectID: site.id, laneID: library.lanes(in: site.id)[0].id, title: "One")
            one.notes = "notes of one"
            one.tagIDs = [tag.id]
            one.moduleID = module.id
            let first = try library.add(one).id
            let second = try library.add(WorkItem(projectID: site.id, title: "Two")).id
            let third = try library.add(WorkItem(projectID: site.id, title: "Three")).id
            let docsItem = try library.add(WorkItem(projectID: docs.id, title: "Guide")).id
            try library.add(WebLink("example.com", title: "Spec"), to: first)
            try library.add(picture, to: first)
            // A change by the person, and one by an agent, so both histories hold something.
            guard var edited = library.item(first) else { throw BoardError("missing") }
            edited.title = "One, renamed"
            try library.update(edited)
            try library.acting(as: "test-agent") { library in
                try library.claim(second, by: "test-agent")
                _ = try library.addTag(to: site.id, name: "by-agent", color: "blue")
            }
            library.togglePin(first)
            library.togglePin(docsItem)
            // Number 3 goes for good, so SIT-3 is never made again.
            library.delete(items: [third])
            library.cycles = [["id": "cycle-1", "project_id": .string(site.id), "name": "Sprint"],
                              ["id": "cycle-2", "project_id": .string(docs.id), "name": "Later"]]
            library.links = [["id": "link-1", "source_item": .string(first), "target_item": .string(second), "type": "blocks"]]
            library.outsideLinks = [["id": "out-1", "task_id": .string(first), "url": "https://example.org"]]
            return [site.id, docs.id, first, second, docsItem]
        }.value
        (site, docs, first, second, docsItem) = (ids[0], ids[1], ids[2], ids[3], ids[4])
    }

    func remove() { try? FileManager.default.removeItem(at: store.folder) }

    var library: Library { get throws { try store.load().library } }

    func export(only project: String? = nil) throws -> Data { try store.export(library, only: project) }
}

/// An empty folder to import into.
private func emptyStore() -> Store {
    Store(folder: FileManager.default.temporaryDirectory.appending(path: "round-trip-empty-\(UUID().uuidString)"))
}

/// As the app does it: the preview is made against the board, then the file is merged inside one locked edit.
@discardableResult
private func importFile(_ data: Data, into store: Store) throws -> Library {
    let board = try store.load().library
    let preview = try ImportPreview(data: data, board: board)
    var refusal: (any Error)?
    let incoming = store.importing(data, shown: preview) { change in
        do { try store.edit(change) } catch { refusal = error }
        return refusal == nil
    }
    if let refusal { throw refusal }
    return try #require(incoming)
}

@Suite struct ARichBoardGoesOutAndComesBackWhole {
    @Test func intoAnEmptyBoardEverythingArrives() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        let original = try rich.library
        // The file for another Mac asks nothing of an empty board.
        let data = try rich.export()
        #expect(!(try ImportPreview(data: data, board: Library())).needsConfirmation)

        try importFile(data, into: empty)
        let arrived = try empty.load().library

        // Each part of the file is checked on its own, so a failure says what was lost.
        #expect(arrived.projects == original.projects)
        #expect(arrived.lanes == original.lanes)
        #expect(arrived.tags == original.tags)
        #expect(arrived.modules == original.modules)
        #expect(arrived.items == original.items)
        #expect(arrived.history == original.history)
        #expect(arrived.boardHistory == original.boardHistory)
        #expect(arrived.pins == original.pins)
        #expect(arrived.cycles == original.cycles)
        #expect(arrived.links == original.links)
        #expect(arrived.outsideLinks == original.outsideLinks)
        #expect(arrived.retiredNumbers == original.retiredNumbers)
        #expect(arrived == original)

        // Something is really in each of them, so the lines above are not about nothing.
        #expect(!arrived.history(of: rich.first).isEmpty)
        #expect(arrived.history(of: rich.second).contains { $0.actor == "test-agent" })
        #expect(arrived.boardHistory.contains { $0.actor == "test-agent" })
        #expect(arrived.pins.count == 2 && arrived.cycles.count == 2 && arrived.links.count == 1)
        #expect(arrived.outsideLinks.count == 1 && arrived.retiredNumbers[rich.site] == 3)
        #expect(arrived.item(rich.first)?.links.map(\.title) == ["Spec"])
    }

    @Test func theImageFileArrivesWithIt() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        try importFile(rich.export(), into: empty)
        #expect(try Data(contentsOf: empty.file(of: rich.picture)) == png)
        #expect(try empty.load().library.item(rich.first)?.images == [rich.picture])
    }

    @Test func aRetiredNumberIsNeverMadeAgainOnTheNewBoard() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        try importFile(rich.export(), into: empty)
        let number = try empty.edit { library in
            try library.add(WorkItem(projectID: rich.site, title: "Later")).number
        }.value
        // SIT-1 and SIT-2 are there and SIT-3 was deleted.
        #expect(number == 4)
    }

    @Test func intoTheSameBoardNothingChangesAndNothingIsAdded() throws {
        let rich = try Rich()
        defer { rich.remove() }
        let before = try rich.library
        let data = try rich.export()
        // It replaces everything it holds, so it asks.
        #expect(try ImportPreview(data: data, board: before).needsConfirmation)

        let incoming = try importFile(data, into: rich.store)

        #expect(try rich.library == before)
        #expect(incoming.items.count == before.items.count)
        // No record of the import is planted in anyone's history.
        #expect(try rich.library.history == before.history)
        #expect(try rich.library.boardHistory == before.boardHistory)
        #expect(try Data(contentsOf: rich.store.file(of: rich.picture)) == png)
    }

    @Test func twiceIsTheSameAsOnce() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        let data = try rich.export()
        try importFile(data, into: empty)
        let once = try empty.load().library
        try importFile(data, into: empty)
        #expect(try empty.load().library == once)
    }

    @Test func workOnTheBoardThatTheFileDoesNotHoldStaysAndNoCounterGoesDown() throws {
        let rich = try Rich()
        defer { rich.remove() }
        let data = try rich.export()
        let later = try rich.store.edit { library -> (item: String, project: String) in
            // After the export: an item, a project, a number retired further on, and a pin.
            let project = try library.addProject(name: "Newer", key: "NEW")
            let extra = try library.add(WorkItem(projectID: rich.site, title: "After the file")).id
            library.togglePin(extra)
            library.retiredNumbers[rich.site] = 9
            return (extra, project.id)
        }.value
        let before = try rich.library

        try importFile(data, into: rich.store)
        let after = try rich.library

        #expect(after.item(later.item)?.title == "After the file")
        #expect(after.project(later.project) != nil)
        #expect(after.isPinned(later.item))
        // The higher number wins: an item made now must not take a number that was once used.
        #expect(after.retiredNumbers[rich.site] == 9)
        #expect(after.items.count == before.items.count)
        #expect(after.history(of: later.item) == before.history(of: later.item))
    }

    @Test func aRaisedRetiredNumberInTheFileArrivesAndIsAskedAbout() throws {
        let rich = try Rich()
        defer { rich.remove() }
        let data = try rich.export()
        try rich.store.edit { $0.retiredNumbers[rich.site] = 1 }
        let preview = try ImportPreview(data: data, board: rich.library)
        #expect(preview.message.contains("Raises the next item number in 1 project."))
        try importFile(data, into: rich.store)
        #expect(try rich.library.retiredNumbers[rich.site] == 3)
    }

    @Test func oneProjectGoesOutWithOnlyItsOwn() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        let original = try rich.library
        try importFile(rich.export(only: rich.docs), into: empty)
        let arrived = try empty.load().library

        #expect(arrived.projects.map(\.id) == [rich.docs])
        #expect(arrived.items.map(\.id) == [rich.docsItem])
        #expect(arrived.cycles.map { $0["id"] as String? } == ["cycle-2"])
        #expect(arrived.retiredNumbers[rich.site] == nil)
        #expect(arrived.boardHistory.allSatisfy { $0.projectID == rich.docs })
        #expect(arrived.pins.map(\.itemID) == [rich.docsItem])
        #expect(arrived.links.isEmpty && arrived.outsideLinks.isEmpty)
        #expect(arrived.history.allSatisfy { $0.itemID == rich.docsItem })
        #expect(arrived.items == original.items.filter { $0.projectID == rich.docs })
    }

    @Test func oneProjectOntoTheBoardLeavesTheRestAlone() throws {
        let rich = try Rich()
        defer { rich.remove() }
        let before = try rich.library
        try importFile(rich.export(only: rich.docs), into: rich.store)
        let after = try rich.library
        #expect(after.items(in: rich.site) == before.items(in: rich.site))
        #expect(after.cycles.count == 2 && after.links == before.links && after.outsideLinks == before.outsideLinks)
        #expect(after.retiredNumbers == before.retiredNumbers)
        // Replaced items' records move to the end, so the same records, not the same order.
        #expect(Set(after.history) == Set(before.history) && after.history.count == before.history.count)
    }
}

@Suite struct AFileThatCannotBeKeptWholeSaysSoOnTheWayBack {
    /// A board that the file holds only half of must not come back looking whole: what is left out is named.
    @Test func anImageThatWentMissingIsNamedOnExportAndLeftOutOnImport() throws {
        let rich = try Rich()
        let empty = emptyStore()
        defer { rich.remove(); try? FileManager.default.removeItem(at: empty.folder) }
        try FileManager.default.removeItem(at: rich.store.file(of: rich.picture))
        var leftOut: [String] = []
        let data = try rich.store.export(rich.library) { item, picture in leftOut.append("\(item.id) \(picture.id)") }
        #expect(leftOut == ["\(rich.first) \(rich.picture.id)"])
        try importFile(data, into: empty)
        // The picture is not made up: the item has none and no file is made.
        #expect(try empty.load().library.item(rich.first)?.images == [])
        #expect(!FileManager.default.fileExists(atPath: empty.file(of: rich.picture).path))
    }
}

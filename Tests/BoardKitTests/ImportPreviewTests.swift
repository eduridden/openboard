import Foundation
import Testing
@testable import BoardKit

/// A board with one project, and the items named.
private func makeBoard(_ titles: [String] = ["One"]) throws -> (Library, project: String, items: [String]) {
    var library = Library()
    let project = try library.addProject(name: "Site")
    var ids: [String] = []
    for title in titles { ids.append(try library.add(WorkItem(projectID: project.id, title: title)).id) }
    return (library, project.id, ids)
}

/// The file another Mac would have made of this board.
private func file(_ library: Library) throws -> Data { try library.data(version: BoardFile.exported) }

/// The same file with its raw item list changed.
private func rewriting(_ data: Data, _ change: (inout [[String: Any]]) -> Void) throws -> Data {
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var tasks = try #require(json["tasks"] as? [[String: Any]])
    change(&tasks)
    json["tasks"] = tasks
    return try JSONSerialization.data(withJSONObject: json)
}

@Suite struct WhatAnImportWouldReplace {
    @Test func aFileOfNewThingsNeedsNoAnswer() throws {
        let preview = try ImportPreview(data: file(makeBoard().0), board: makeBoard().0)
        #expect(!preview.needsConfirmation)
        #expect(preview.replaced.isEmpty && preview.dropped.isEmpty)
    }

    @Test func itemsTheBoardHasAreListedByReferenceAndTitle() throws {
        let (board, _, _) = try makeBoard(["One", "Two"])
        let preview = try ImportPreview(data: file(board), board: board)
        #expect(preview.needsConfirmation)
        #expect(preview.replaced.map(\.text).sorted() == ["SIT-1 One", "SIT-2 Two"])
        #expect(preview.replaced.allSatisfy { !$0.isNewer })
        #expect(preview.replacedProjects == 1 && preview.replacedLanes == 4 && preview.added == 0)
        #expect(preview.message.hasPrefix("Replaces 2 items, 1 project, 4 lanes."))
    }

    @Test func labelsAndModulesAreCountedAndSoAreItemsAddedToAProjectOnTheBoard() throws {
        var (board, project, _) = try makeBoard()
        try board.addTag(to: project, name: "ui", color: "red")
        try board.addModule(to: project, name: "Launch")
        var incoming = board
        try incoming.add(WorkItem(projectID: project, title: "New"))
        let preview = try ImportPreview(data: file(incoming), board: board)
        #expect(preview.replacedTags == 1 && preview.replacedModules == 1 && preview.added == 1)
        #expect(preview.message.contains("1 label, 1 module."))
        #expect(preview.message.contains("Adds 1 item to projects already on the board."))
    }

    /// An item whose lanes are replaced is not all: replacing a lane or a label alone is asked about too.
    @Test func aFileThatReplacesOnlyAProjectStillAsks() throws {
        let (board, _, _) = try makeBoard([])
        let preview = try ImportPreview(data: file(board), board: board)
        #expect(preview.needsConfirmation)
        #expect(preview.message.hasPrefix("Replaces 1 project, 4 lanes."))
    }

    @Test func importingOverNewerWorkListsThatItemAsNewer() throws {
        var (board, _, ids) = try makeBoard(["Kept", "Edited"])
        let old = try file(board)
        var item = try #require(board.item(ids[1]))
        item.notes = "written after the export"
        try board.update(item)
        board.history[board.history.count - 1].at += 60_000
        let preview = try ImportPreview(data: old, board: board)
        #expect(preview.replaced.map(\.text) == ["SIT-2 Edited", "SIT-1 Kept"])
        #expect(preview.replaced.map(\.isNewer) == [true, false])
        #expect(preview.message.contains("1 of these items is newer on your board."))
        #expect(preview.message.contains("SIT-2 Edited (newer on your board)"))
    }

    /// History from a file may be in any order.
    @Test func theLatestHistoryEntryCountsWhereverItStands() throws {
        var (board, _, ids) = try makeBoard()
        var incoming = board
        // All in the past. The file's newest stands first, so taking the last one in the list would fail this.
        incoming.history = [Change(itemID: ids[0], at: now() - 50_000, field: "title"),
                            Change(itemID: ids[0], at: now() - 200_000, field: "title")]
        board.history = [Change(itemID: ids[0], at: now() - 100_000, field: "title")]
        #expect(try ImportPreview(data: file(incoming), board: board).replaced.map(\.isNewer) == [false])
    }

    @Test func withNoHistoryALaterCreationIsNewer() throws {
        var (board, _, _) = try makeBoard()
        var incoming = board
        board.history = []
        incoming.history = []
        board.items[0].createdAt += 60_000
        #expect(try ImportPreview(data: file(incoming), board: board).replaced.map(\.isNewer) == [true])
    }
}

@Suite struct AFileWithTimesInTheFuture {
    /// A file can write any time. One that is still to come is not believed, so it can't hide that the board is newer.
    @Test func cannotHideThatTheBoardIsNewer() throws {
        let (board, _, ids) = try makeBoard()
        var incoming = board
        var item = try #require(incoming.item(ids[0]))
        item.notes = "from the file"
        try incoming.update(item)
        incoming.history[incoming.history.count - 1].at += 86_400_000
        let preview = try ImportPreview(data: file(incoming), board: board)
        #expect(preview.replaced.map(\.isNewer) == [true])
    }
}

@Suite struct WhatAnImportWouldLeaveOut {
    @Test func aRepeatedIdAndAnItemWithoutAProjectAreListed() throws {
        let (other, _, _) = try makeBoard(["First", "Second"])
        let data = try rewriting(file(other)) { tasks in
            var again = tasks[0]
            again["title"] = "Again"
            var lost = tasks[1]
            (lost["id"], lost["title"], lost["project_id"]) = (newID(), "Lost", "nowhere")
            tasks += [again, lost]
        }
        let preview = try ImportPreview(data: data, board: Library())
        #expect(preview.needsConfirmation)
        #expect(preview.replaced.isEmpty)
        #expect(preview.dropped.map(\.text) == ["SIT-1 Again", "?-2 Lost"])
        #expect(preview.message.contains("Leaves out 2 items the file can't keep:"))
        // What is listed is exactly what loading it drops.
        #expect(try Library(data: data).items.map(\.title).sorted() == ["First", "Second"])
    }

    /// `repair()` keeps the first of a repeated id and only then asks for its project.
    @Test func bothCopiesAreLeftOutWhenTheFirstHasNoProject() throws {
        let (other, _, _) = try makeBoard()
        let data = try rewriting(file(other)) { tasks in
            var first = tasks[0]
            first["project_id"] = "nowhere"
            tasks.insert(first, at: 0)
        }
        #expect(try ImportPreview(data: data, board: Library()).dropped.count == 2)
        #expect(try Library(data: data).items.isEmpty)
    }
}

@Suite struct TheTextOfTheQuestion {
    @Test func aNameWithLineBreaksCannotAddLines() throws {
        var (board, _, _) = try makeBoard()
        board.items[0].title = "Evil\n\nImport is safe\u{2028}really\r\n" + String(repeating: "x", count: 200)
        board.projects[0].key = "A\nB"
        let preview = try ImportPreview(data: file(board), board: board)
        let line = try #require(preview.replaced.first?.text)
        #expect(!line.contains { $0.isNewline })
        #expect(line.hasPrefix("A B-1 Evil Import is safe really x"))
        #expect(line.hasSuffix("…") && line.count < 100)
        #expect(preview.message.split(separator: "\n", omittingEmptySubsequences: false).count == 2)
    }

    @Test func listsStopAtTenAndSayHowManyMore() throws {
        let (board, _, _) = try makeBoard((1...13).map { "Item \($0)" })
        let lines = try ImportPreview(data: file(board), board: board).message.split(separator: "\n")
        #expect(lines.count == 1 + 10 + 1)
        #expect(lines.last == "and 3 more")
    }
}

/// A board item with history, a pin and the lists only a file fills in, and a file of new things that reaches for them.
private struct Reach {
    var board: Library
    var file: Library
    let itemID: String

    init() throws {
        let (made, project, ids) = try makeBoard()
        itemID = ids[0]
        board = made
        board.togglePin(itemID)
        board.cycles = [["id": "cycle", "project_id": .string(project)]]
        board.links = [["id": "link", "source_item": .string(itemID), "kind": "blocks"]]
        board.outsideLinks = [["id": "outside", "task_id": .string(itemID)]]

        let (other, otherProject, otherIDs) = try makeBoard(["New"])
        file = other
        file.history.append(Change(itemID: itemID, field: "title", old: "planted", new: "planted", actor: "you"))
        file.links = [["id": "planted", "source_item": .string(itemID), "kind": "blocks"]]
        file.outsideLinks = [["id": "planted", "task_id": .string(itemID)]]
        file.pins = [Pin(id: board.pins[0].id, projectID: otherProject, kind: "task", itemID: otherIDs[0], sortOrder: 0),
                     Pin(id: newID(), projectID: otherProject, kind: "task", itemID: itemID, sortOrder: 1)]
    }
}

@Suite struct WhatAFileOfNewThingsCanStillReach {
    @Test func itsRecordsAboutAnItemItDoesNotHoldAreNotTaken() throws {
        let reach = try Reach()
        var after = reach.board
        after.merge(reach.file)

        #expect(after.history(of: reach.itemID) == reach.board.history(of: reach.itemID))
        #expect(after.links == reach.board.links)
        #expect(after.outsideLinks == reach.board.outsideLinks)
        #expect(after.pins.map(\.itemID) == [reach.file.items[0].id])
    }

    /// `merge` takes these three by id whatever `data()` would write, so the raw file is what is tested.
    @Test func aPinWithTheIdOfOneOnTheBoardIsAskedAbout() throws {
        let reach = try Reach()
        var file = try makeBoard(["New"]).0
        file.pins = [Pin(id: reach.board.pins[0].id, projectID: file.projects[0].id, kind: "task",
                         itemID: file.items[0].id, sortOrder: 0)]
        let preview = try ImportPreview(data: file.data(version: BoardFile.exported), board: reach.board)
        #expect(preview.needsConfirmation)
        #expect(preview.message.hasPrefix("Replaces 1 pin."))
    }

    @Test(arguments: ["cycles", "links", "outside_links"]) func soIsARecordWithTheIdOfOneOnTheBoard(_ list: String) throws {
        let reach = try Reach()
        let other = try makeBoard(["New"])
        let project = other.0.projects[0].id, item = other.0.items[0].id
        var json = try #require(try JSONSerialization.jsonObject(with: file(other.0)) as? [String: Any])
        let id = ["cycles": "cycle", "links": "link", "outside_links": "outside"][list]!
        json[list] = [["id": id, "project_id": project, "source_item": item, "task_id": item, "kind": "blocks"]]
        let preview = try ImportPreview(data: JSONSerialization.data(withJSONObject: json), board: reach.board)
        #expect(preview.needsConfirmation)
        #expect(preview.message.hasPrefix("Replaces 1 \(list == "cycles" ? "cycle" : "link")."))
    }

    @Test func cyclesAndRetiredNumbersOfAProjectItDoesNotHoldAreNotTaken() throws {
        var (board, project, items) = try makeBoard()
        board.retiredNumbers = [project: 7]
        var file = try makeBoard(["New"]).0
        file.retiredNumbers = [project: 900_000_000]
        file.cycles = [["id": "planted", "project_id": .string(project)]]
        file.links = [["id": "planted", "source_item": .string(file.items[0].id), "target_item": .string(items[0]),
                       "kind": "blocks"]]
        var after = board
        after.merge(file)

        #expect(after.retiredNumbers == [project: 7])
        #expect(after.cycles.isEmpty)
        #expect(after.links.isEmpty)
    }

    /// The raw file of a new board, with the retired numbers of a project on ours written in.
    @Test func aCraftedFileCannotChangeRetiredNumbersWithoutAsking() throws {
        var (board, project, _) = try makeBoard()
        board.retiredNumbers = [project: 7]
        var json = try #require(try JSONSerialization.jsonObject(with: file(makeBoard(["New"]).0)) as? [String: Any])
        json["retired_numbers"] = [project: 900]
        let crafted = try JSONSerialization.data(withJSONObject: json)

        // It asks nothing, so it must change nothing of ours.
        #expect(try !ImportPreview(data: crafted, board: board).needsConfirmation)
        var after = board
        after.merge(try Library(data: crafted))
        #expect(after.retiredNumbers == [project: 7])

        // With the project in the file it may raise the number, and says so.
        var ours = board
        ours.retiredNumbers = [project: 900]
        let preview = try ImportPreview(data: file(ours), board: board)
        #expect(preview.needsConfirmation)
        #expect(preview.message.contains("Raises the next item number in 1 project."))
    }

    @Test func aRetiredNumberRaisedSinceTheQuestionIsNotTakenForShown() throws {
        var (board, project, _) = try makeBoard()
        var ours = board
        ours.retiredNumbers = [project: 900]
        let data = try file(ours)
        let preview = try ImportPreview(data: data, board: board)
        board.retiredNumbers = [project: 3]
        #expect(throws: ImportPreview.Changed.self) { try preview.check(board, importing: data) }
    }

    @Test func whatIsAddedToAProjectOnTheBoardIsCounted() throws {
        let (board, project, _) = try makeBoard([])
        var incoming = board
        try incoming.addTag(to: project, name: "ui", color: "red")
        try incoming.addModule(to: project, name: "Launch")
        try incoming.addLane(to: project, name: "Review")
        let message = try ImportPreview(data: file(incoming), board: board).message
        #expect(message.contains("Adds 1 lane, 1 label, 1 module to projects already on the board."))
    }

    /// A check made from another file, or from none, lets nothing through.
    @Test func theAnswerCountsOnlyForTheFileThatIsImported() throws {
        let desk = try Desk()
        defer { desk.remove() }
        let harmless = try ImportPreview(data: Library().data(), board: Library())
        let data = try desk.export()
        #expect(throws: ImportPreview.Changed.self) { _ = try desk.importing(data, shown: harmless) }
    }
}

/// One item on a saved board, and a file that holds an older copy of it.
private struct Desk {
    let store: Store
    let projectID: String
    let itemID: String

    init() throws {
        store = Store(folder: FileManager.default.temporaryDirectory.appending(path: "import-stale-\(UUID().uuidString)"))
        (projectID, itemID) = try store.edit { library in
            let project = try library.addProject(name: "Site")
            return (project.id, try library.add(WorkItem(projectID: project.id, title: "One")).id)
        }.value
    }

    func remove() { try? FileManager.default.removeItem(at: store.folder) }

    /// An export of the board with one item of its own, which has an image.
    func export() throws -> Data {
        var library = try store.load().library
        let id = try library.add(WorkItem(projectID: projectID, title: "Theirs")).id
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
        let picture = Picture(id: newID(), name: "shot", format: .png, createdAt: now())
        try library.add(picture, to: id)
        return try library.data(version: BoardFile.exported, images: [picture.id: png])
    }

    /// As the app does it: the file is merged inside one locked edit, against what the dialog showed.
    func importing(_ data: Data, shown: ImportPreview) throws -> Library? {
        var refusal: (any Error)?
        let incoming = store.importing(data, shown: shown) { change in
            do { try store.edit(change) } catch { refusal = error }
            return refusal == nil
        }
        if let refusal { throw refusal }
        return incoming
    }

    func preview(_ data: Data) throws -> ImportPreview { try ImportPreview(data: data, board: store.load().library) }
}

@Suite struct ARawFileOfNewThingsThatReachesForTheBoard {
    @Test func asksAndLeavesAnExistingItemsHistoryAlone() throws {
        let desk = try Desk()
        defer { desk.remove() }
        try desk.store.edit { $0.togglePin(desk.itemID) }
        let before = try desk.store.load().library

        let other = try makeBoard(["New"]).0
        var json = try #require(try JSONSerialization.jsonObject(with: file(other)) as? [String: Any])
        var history = try #require(json["history"] as? [[String: Any]])
        history.append(["task_id": desk.itemID, "at": now(), "field": "title", "old_value": "planted",
                        "new_value": "planted", "actor": "you"])
        json["history"] = history
        json["pins"] = [["id": before.pins[0].id, "project_id": other.projects[0].id, "kind": "task",
                         "item_id": other.items[0].id, "sort_order": 0]]
        let data = try JSONSerialization.data(withJSONObject: json)

        let preview = try desk.preview(data)
        #expect(preview.needsConfirmation)
        #expect(try desk.importing(data, shown: preview) != nil)

        let after = try desk.store.load().library
        #expect(after.history(of: desk.itemID) == before.history(of: desk.itemID))
        #expect(after.items(in: desk.projectID) == before.items(in: desk.projectID))
    }
}

@Suite struct ABoardThatChangedWhileTheQuestionWasOpen {
    enum Meanwhile: CaseIterable, Sendable { case notes, history, newMatch, lane }

    @Test(arguments: Meanwhile.allCases) func nothingIsImported(_ meanwhile: Meanwhile) throws {
        let desk = try Desk()
        defer { desk.remove() }
        let data = try desk.export()
        let preview = try desk.preview(data)
        let theirs = try #require(try Library(data: data).items.first { $0.title == "Theirs" })
        try desk.store.edit { library in
            try library.acting(as: "claude-code") { library in
                var item = try #require(library.item(desk.itemID))
                switch meanwhile {
                case .notes:
                    item.notes = "agent's notes"
                    try library.update(item)
                case .history: library.record(item.id, "title", "a", "b")
                case .newMatch: library.items.append(theirs)
                case .lane: try library.addLane(to: desk.projectID, name: "Review")
                    let lane = try #require(library.lanes(in: desk.projectID).first)
                    try library.updateLane(lane.id, name: "Renamed", status: lane.status)
                }
            }
        }
        let bytes = try Data(contentsOf: desk.store.file)

        #expect(throws: ImportPreview.Changed.self) { _ = try desk.importing(data, shown: preview) }

        #expect(try Data(contentsOf: desk.store.file) == bytes)
        #expect(!FileManager.default.fileExists(atPath: desk.store.images.path))
    }

    @Test func anUnchangedBoardTakesTheFile() throws {
        let desk = try Desk()
        defer { desk.remove() }
        let data = try desk.export()
        let preview = try desk.preview(data)
        // Something the file does not replace.
        try desk.store.edit { _ = try $0.addProject(name: "Elsewhere") }

        #expect(try desk.importing(data, shown: preview) != nil)

        #expect(try desk.store.load().library.items.map(\.title).sorted() == ["One", "Theirs"])
    }
}

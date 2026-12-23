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
        incoming.history.insert(Change(itemID: ids[0], at: now() + 100_000, field: "title"), at: 0)
        board.history.append(Change(itemID: ids[0], at: now() + 50_000, field: "title"))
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

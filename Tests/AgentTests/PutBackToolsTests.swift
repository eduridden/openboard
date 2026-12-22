import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// Records made by the real tools, put back the way the app will: one `Store.edit`, with no saved copy of the board.
private struct ToolBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store
    var tools: Tools

    init() throws {
        store = Store(folder: folder)
        tools = Tools(store: store)
        tools.introduce("test-agent")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try call("create_project", ["name": "Acting"])
        try call("create_items", ["project": "ACT", "items": [
            ["title": "one", "lane": "To Do"], ["title": "two", "lane": "To Do"], ["title": "three", "lane": "Done"],
            ["title": "four"],
        ]])
        try call("archive_item", ["id": "ACT-2"])
        try call("claim_item", ["id": "ACT-4"])
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    mutating func call(_ name: String, _ arguments: JSONValue) throws {
        let tool = try #require(Tools.all.first { $0.name == name })
        _ = try tools.call(tool, arguments)
    }

    var library: Library { get throws { try store.load().library } }

    func putBack(_ record: BoardChange) throws { _ = try store.edit { try $0.putBack(record) } }
}

/// The lanes by meaning, and what a change of lanes can alter on each item.
private func meaning(_ library: Library) -> [[String]] {
    let id = library.projects[0].id
    let lanes = library.lanes(in: id).map { [$0.id, $0.name, $0.status.rawValue] }
    let items = library.items.sorted { $0.number < $1.number }.map {
        [$0.laneID, "\($0.sortOrder)", $0.status.rawValue, "\($0.completedAt ?? -1)", $0.agent, $0.agentSession,
         "\($0.archivedAt ?? -1)"]
    }
    return lanes + items
}

/// Renames, reorders, changes a status to and from Done, and removes To Do, with its live and archived items.
private let reshaped: JSONValue = ["project": "ACT", "lanes": [
    ["name": "In Progress", "status": "done"], ["name": "Later", "status": "backlog"], ["name": "Done", "status": "doing"],
]]

@Suite struct PuttingBackToolChanges {
    @Test func onePutBackUndoesASetLanesCall() throws {
        var board = try ToolBoard()
        defer { board.remove() }
        let before = try meaning(board.library)
        try board.call("set_lanes", reshaped)
        #expect(try meaning(board.library) != before)
        let record = try #require(board.library.boardHistory.last)
        #expect(record.summary.localizedCaseInsensitiveContains("renamed lane “Backlog” to “Later”"))
        try board.putBack(record)
        #expect(try meaning(board.library) == before)
        #expect(throws: BoardError.self) { try board.putBack(record) }
        #expect(try meaning(board.library) == before)
    }

    @Test func twoSetLanesCallsGoBackNewestFirst() throws {
        var board = try ToolBoard()
        defer { board.remove() }
        let before = try meaning(board.library)
        try board.call("set_lanes", reshaped)
        try board.call("set_lanes", ["project": "ACT", "lanes": [["name": "Only", "status": "todo"]]])
        let records = try board.library.boardHistory.suffix(2)
        #expect(throws: BoardError.self) { try board.putBack(records.first!) }
        for record in records.reversed() { try board.putBack(record) }
        #expect(try meaning(board.library) == before)
    }
}

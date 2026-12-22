import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// A board of its own with project "Acting" (ACT) and ACT-1 and ACT-2 in Backlog, made by an agent called test-agent.
private struct ActingBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store
    var tools: Tools
    let picture: String

    init() throws {
        store = Store(folder: folder)
        tools = Tools(store: store)
        tools.introduce("test-agent")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let png = folder.appending(path: "shot.png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
            .write(to: png)
        picture = png.path
        try call("create_project", ["name": "Acting"])
        try call("create_items", ["project": "ACT", "items": [["title": "One"], ["title": "Two"]]])
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    @discardableResult
    mutating func call(_ name: String, _ arguments: JSONValue = [:]) throws -> [JSONValue] {
        let tool = try #require(Tools.all.first { $0.name == name })
        return try tools.call(tool, arguments)
    }

    /// The tool's one JSON answer.
    mutating func answer(_ name: String, _ arguments: JSONValue) throws -> JSONValue {
        let text = try #require(try call(name, arguments).first?["text"]?.text)
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    var bytes: Data { get throws { try Data(contentsOf: store.file) } }
    var library: Library { get throws { try store.load().library } }
}

/// One valid call of one tool, and what has to be on the board first.
private struct Row {
    let tool: String
    var setUp: [(String, JSONValue)] = []
    let arguments: JSONValue
    /// Whether the call writes to item history.
    var history = false
}

private func rows(picture: String) -> [Row] {
    let attach: JSONValue = ["id": "ACT-1", "path": .string(picture)]
    return [
        Row(tool: "list_projects", arguments: [:]),
        Row(tool: "list_items", arguments: [:]),
        Row(tool: "next_item", arguments: [:]),
        Row(tool: "get_item", arguments: ["id": "ACT-1", "history": true]),
        Row(tool: "search_items", arguments: ["query": "One"]),
        Row(tool: "view_image", setUp: [("attach_image", attach)], arguments: ["id": "ACT-1", "image": "1"]),

        Row(tool: "create_items", arguments: ["project": "ACT", "items": [["title": "Three"]]], history: true),
        Row(tool: "update_item", arguments: ["id": "ACT-1", "title": "New", "append_notes": "More.", "lane": "todo"], history: true),
        Row(tool: "edit_link", setUp: [("update_item", ["id": "ACT-1", "add_links": [["url": "example.com"]]])],
            arguments: ["id": "ACT-1", "link": "example.com", "title": "Home"], history: true),
        Row(tool: "attach_image", arguments: attach, history: true),
        Row(tool: "rename_image", setUp: [("attach_image", attach)],
            arguments: ["id": "ACT-1", "image": "1", "name": "Before"], history: true),
        Row(tool: "claim_item", arguments: ["id": "ACT-1"], history: true),
        Row(tool: "release_item", setUp: [("claim_item", ["id": "ACT-1"])], arguments: ["id": "ACT-1"], history: true),
        Row(tool: "archive_item", arguments: ["id": "ACT-1"], history: true),
        Row(tool: "delete_item", arguments: ["id": "ACT-1"], history: true),
        Row(tool: "restore_item", setUp: [("archive_item", ["id": "ACT-1"])], arguments: ["id": "ACT-1"], history: true),
        Row(tool: "create_project", arguments: ["name": "Second"]),
        Row(tool: "archive_project", arguments: ["project": "ACT"]),
        Row(tool: "delete_project", arguments: ["project": "ACT"]),
        Row(tool: "restore_project", setUp: [("archive_project", ["project": "ACT"])], arguments: ["project": "ACT"]),
        // Taking Backlog away moves the items in it, which their history records.
        Row(tool: "set_lanes", arguments: ["project": "ACT", "lanes": [["name": "Soon", "status": "todo"]]], history: true),
        Row(tool: "create_label", arguments: ["project": "ACT", "name": "Bug"]),
        Row(tool: "create_module", arguments: ["project": "ACT", "name": "Launch"]),
    ]
}

@Suite struct ActingGuard {
    @Test func everyToolHasARow() {
        #expect(rows(picture: "").map(\.tool).sorted() == Tools.all.map(\.name).sorted())
    }

    @Test(arguments: Tools.all.map(\.name))
    func savesOnlyThroughActing(_ name: String) throws {
        var board = try ActingBoard()
        defer { board.remove() }
        let row = try #require(rows(picture: board.picture).first { $0.tool == name }, "\(name) has no row in the table")
        let tool = try #require(Tools.all.first { $0.name == name })
        for (other, arguments) in row.setUp { try board.call(other, arguments) }

        let bytes = try board.bytes, writes = board.tools.actedWrites, history = try board.library.history.count
        try board.call(name, row.arguments)

        if tool.reads {
            #expect(try board.bytes == bytes, "\(name) says it only reads")
            #expect(board.tools.actedWrites == writes)
        } else {
            #expect(try board.bytes != bytes, "the row for \(name) changes nothing, so it proves nothing")
            #expect(board.tools.actedWrites == writes + 1, "\(name) saved without Library.acting(as:)")
            let entries = try board.library.history.dropFirst(history)
            #expect(entries.allSatisfy { $0.actor == "test-agent" }, "\(name) did not record the agent")
            #expect(entries.isEmpty != row.history, "the row for \(name) is wrong about history")
        }
    }
}

@Suite struct DeleteAnswers {
    @Test func deletingAnItemArchivesItOnce() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        let first = try board.answer("delete_item", ["id": "ACT-1"])
        #expect(first["message"]?.text?.localizedCaseInsensitiveContains("archived") == true)
        #expect(try board.library.items.first { $0.number == 1 }?.archivedAt != nil)

        let bytes = try board.bytes
        let second = try board.answer("delete_item", ["id": "ACT-1"])
        #expect(second["message"]?.text?.localizedCaseInsensitiveContains("archived") == true)
        #expect(try board.bytes == bytes)
    }

    @Test func deletingAProjectArchivesItOnce() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        let first = try board.answer("delete_project", ["project": "ACT"])
        #expect(first["message"]?.text?.localizedCaseInsensitiveContains("archived") == true)
        #expect(try board.library.projects.first { $0.key == "ACT" }?.archived == true)
        #expect(try board.library.items.count == 2)

        let bytes = try board.bytes
        let second = try board.answer("delete_project", ["project": "ACT"])
        #expect(second["message"]?.text?.localizedCaseInsensitiveContains("archived") == true)
        #expect(try board.bytes == bytes)
    }
}

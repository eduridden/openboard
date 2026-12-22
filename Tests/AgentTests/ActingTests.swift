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
    /// Whether the call leaves a record, in item history or in the board history.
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
        Row(tool: "create_project", arguments: ["name": "Second"], history: true),
        Row(tool: "archive_project", arguments: ["project": "ACT"], history: true),
        Row(tool: "delete_project", arguments: ["project": "ACT"], history: true),
        Row(tool: "restore_project", setUp: [("archive_project", ["project": "ACT"])], arguments: ["project": "ACT"], history: true),
        // Taking Backlog away moves the items in it, which their history records.
        Row(tool: "set_lanes", arguments: ["project": "ACT", "lanes": [["name": "Soon", "status": "todo"]]], history: true),
        Row(tool: "create_label", arguments: ["project": "ACT", "name": "Bug"], history: true),
        Row(tool: "create_module", arguments: ["project": "ACT", "name": "Launch"], history: true),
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
        let records = try board.library.boardHistory.count
        try board.call(name, row.arguments)

        if tool.reads {
            #expect(try board.bytes == bytes, "\(name) says it only reads")
            #expect(board.tools.actedWrites == writes)
        } else {
            #expect(try board.bytes != bytes, "the row for \(name) changes nothing, so it proves nothing")
            #expect(board.tools.actedWrites == writes + 1, "\(name) saved without Library.acting(as:)")
            let actors = try board.library.history.dropFirst(history).map(\.actor)
                + board.library.boardHistory.dropFirst(records).map(\.actor)
            #expect(actors.allSatisfy { $0 == "test-agent" }, "\(name) did not record the agent")
            #expect(actors.isEmpty != row.history, "the row for \(name) is wrong about history")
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

@Suite struct BoardRecordsThroughTheTools {
    /// The records one call adds, each under the agent's name.
    private func added(_ board: inout ActingBoard, _ tool: String, _ arguments: JSONValue) throws -> [BoardChange] {
        let before = try board.library.boardHistory
        try board.call(tool, arguments)
        let after = try board.library.boardHistory
        #expect(Array(after.prefix(before.count)) == before)
        let added = Array(after.dropFirst(before.count))
        #expect(added.allSatisfy { $0.actor == "test-agent" })
        return added
    }

    private let lanes: JSONValue = ["project": "ACT", "lanes": [["name": "Soon", "status": "todo"]]]

    @Test func lanesLabelsAndModulesEachAddOneRecord() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        let set = try added(&board, "set_lanes", lanes)
        let label = try added(&board, "create_label", ["project": "ACT", "name": "Bug", "color": "red"])
        let module = try added(&board, "create_module", ["project": "ACT", "name": "Launch", "description": "Ship"])
        #expect(set.count == 1 && label.count == 1 && module.count == 1)

        guard case let .lanes(old, new, items) = try #require(set.first).content,
              case let .labels(labels) = try #require(label.first).content,
              case let .modules(modules) = try #require(module.first).content
        else { Issue.record("Wrong kinds."); return }
        #expect(old.map(\.name) == ["Backlog", "To Do", "In Progress", "Done"] && new.map(\.name) == ["Soon"])
        #expect(new[0].id == old[1].id && items.count == 2)
        #expect(labels.map(\.old) == [nil] && labels.map { $0.new?.name } == ["Bug"] && labels[0].new?.color == "red")
        #expect(modules.map(\.old) == [nil] && modules.map { $0.new?.name } == ["Launch"] && modules[0].new?.description == "Ship")

        #expect(try added(&board, "set_lanes", lanes).isEmpty)
    }

    @Test(arguments: [nil, lanesForANewProject])
    func aNewProjectAddsOneProjectRecordOnly(_ lanes: JSONValue?) throws {
        var board = try ActingBoard()
        defer { board.remove() }
        var arguments: [String: JSONValue] = ["name": "Second"]
        arguments["lanes"] = lanes
        let records = try added(&board, "create_project", .object(arguments))
        #expect(records.map(\.content) == [.project(name: "Second", wasArchived: nil, archived: false)])
        #expect(try records.first?.projectID == board.library.projects.first { $0.name == "Second" }?.id)
    }

    @Test(arguments: ["archive_project", "delete_project"])
    func archivingAndRestoringAProjectEachAddOneRecord(_ tool: String) throws {
        var board = try ActingBoard()
        defer { board.remove() }
        let away = try added(&board, tool, ["project": "ACT"])
        #expect(away.map(\.content) == [.project(name: "Acting", wasArchived: false, archived: true)])
        #expect(try added(&board, tool, ["project": "ACT"]).isEmpty)
        let back = try added(&board, "restore_project", ["project": "ACT"])
        #expect(back.map(\.content) == [.project(name: "Acting", wasArchived: true, archived: false)])
        // Restoring what isn't archived is refused.
        #expect(throws: BoardError.self) { try added(&board, "restore_project", ["project": "ACT"]) }
        #expect(try board.library.boardHistory.count == 3)
    }

    /// Takes every lane but a new Done one away, so both items move and the claim on one ends.
    @Test func eachItemSetLanesAlteredHasOneEntryForEachThingThatChanged() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        try board.call("claim_item", ["id": "ACT-1"])
        let count = try board.library.history.count
        try board.call("set_lanes", ["project": "ACT", "lanes": [["name": "Shipped", "status": "done"]]])
        let library = try board.library
        let one = try #require(library.items.first { $0.number == 1 }), two = try #require(library.items.first { $0.number == 2 })
        let added = library.history.dropFirst(count)
        func entries(_ item: WorkItem) -> [[String]] {
            added.filter { $0.itemID == item.id }.map { [$0.field, $0.old, $0.new] }.sorted { $0[0] < $1[0] }
        }
        #expect(one.agent.isEmpty)
        #expect(entries(one) == [["agent", "test-agent", ""], ["status", "In Progress", "Shipped"]])
        #expect(entries(two) == [["status", "Backlog", "Shipped"]])
        #expect(added.allSatisfy { $0.actor == "test-agent" })
    }

    @Test func aLaneThatOnlyChangesItsStatusIsRecordedByStatusTitles() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        try board.call("claim_item", ["id": "ACT-1"])
        let count = try board.library.history.count
        try board.call("set_lanes", ["project": "ACT", "lanes": [
            ["name": "Backlog", "status": "backlog"], ["name": "To Do", "status": "todo"],
            ["name": "In Progress", "status": "done"], ["name": "Done", "status": "done"],
        ]])
        let added = try board.library.history.dropFirst(count)
        #expect(added.map { [$0.field, $0.old, $0.new] }.sorted { $0[0] < $1[0] }
            == [["agent", "test-agent", ""], ["status", "In Progress", "Done"]])
    }

    @Test func anAgentWithNoNameIsRecordedAsTheServersStandIn() {
        #expect(Library.unnamedAgent == Tools.standIn)
    }

    @Test func noToolAnswerHoldsTheRecords() throws {
        var board = try ActingBoard()
        defer { board.remove() }
        try board.call("set_lanes", lanes)
        for (tool, arguments) in [("list_projects", [:]), ("list_items", [:]), ("next_item", [:]),
                                  ("get_item", ["id": "ACT-1", "history": true]), ("search_items", ["query": "One"])] as [(String, JSONValue)] {
            let text = try board.call(tool, arguments).compactMap { $0["text"]?.text }.joined()
            #expect(!text.isEmpty && !text.contains("board_history") && !text.contains("new_lanes"))
        }
    }
}

private let lanesForANewProject: JSONValue = [["name": "Now", "status": "doing"]]

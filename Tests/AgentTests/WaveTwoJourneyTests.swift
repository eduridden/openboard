import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// A temporary data folder, and agent calls the way the hand scripts send them: a new server for each call, with the
/// handshake, then the tool.
private struct Desk {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store

    init(sample: Bool = false) throws {
        store = Store(folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if sample {
            let fixture = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "BoardKitTests/Fixtures/sample-data.json")
            try FileManager.default.copyItem(at: fixture, to: store.file)
        }
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    /// The result of one call, as the server answers it.
    func result(_ tool: String, _ arguments: JSONValue) throws -> JSONValue {
        let server = Server(store: store)
        let hello: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": "initialize",
                                "params": ["protocolVersion": "2025-06-18", "clientInfo": ["name": "hand-test"]]]
        let call: JSONValue = ["jsonrpc": "2.0", "id": 2, "method": "tools/call",
                               "params": ["name": .string(tool), "arguments": arguments]]
        var answer: String?
        for line in [hello, call] {
            answer = server.reply(to: String(decoding: try JSONEncoder().encode(line), as: UTF8.self))
        }
        let reply = try JSONDecoder().decode(JSONValue.self, from: Data(#require(answer).utf8))
        return try #require(reply["result"])
    }

    /// As `result`, and the call must not be refused.
    func agent(_ tool: String, _ json: String) throws {
        let answer = try result(tool, JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)))
        #expect(answer["isError"] == nil, "\(tool): \(answer)")
    }

    var library: Library { get throws { try store.load().library } }

    func putBack(_ record: BoardChange) throws { _ = try store.edit { try $0.putBack(record) } }

    func refusal(_ record: BoardChange) throws -> String {
        let bytes = try Data(contentsOf: store.file)
        var message = ""
        do {
            try putBack(record)
            Issue.record("Put back.")
        } catch {
            message = error.localizedDescription
        }
        #expect(try Data(contentsOf: store.file) == bytes)
        return message
    }
}

private extension Library {
    func keyed(_ key: String) -> Project { projects.first { $0.key == key }! }
    func laneNames(_ key: String) -> [String] { lanes(in: keyed(key).id).map(\.name) }
}

/// The server lines of `docs/75-usertests/2026-12-22-agent-changes-window.md`, and what its Put back buttons do. The
/// screen itself is checked by hand.
@Suite struct AgentChangesWindowScript {
    @Test func stepsThreeToTen() throws {
        let desk = try Desk(sample: true)
        defer { desk.remove() }
        #expect(try desk.library.boardHistory.isEmpty)
        try desk.agent("create_label", #"{"project":"JP","name":"Kanji","color":"red"}"#)
        try desk.agent("create_module", #"{"project":"JP","name":"Grammar","description":"Particles"}"#)
        try desk.agent("set_lanes", #"{"project":"JP","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Check","status":"doing"},{"name":"Done","status":"done"}]}"#)
        let lanesBefore = ["Backlog", "To Do", "In Progress", "Done"]
        try desk.agent("create_project", #"{"name":"Garden","key":"GAR"}"#)
        try desk.agent("archive_project", #"{"project":"HOME"}"#)

        // Step 3: the rows from the top.
        let records = try Array(desk.library.boardHistory.reversed())
        #expect(records.map(\.actor) == Array(repeating: "hand-test", count: 5))
        #expect(records.map(\.summary) == [
            "Archived the project “Home Renovation” (was active)",
            "Created the project “Garden”",
            "Added lane “Check” (In Progress)",
            "Created module “Grammar”",
            "Created label “Kanji” (red)",
        ])
        #expect(records.map(\.removes) == [[], [], ["Check"], ["Grammar"], ["Kanji"]])

        try desk.putBack(records[0])  // Step 4
        #expect(try !desk.library.keyed("HOME").archived)
        try desk.putBack(records[1])  // Step 5
        #expect(try desk.library.keyed("GAR").archived)

        let cards = try desk.library.items
        try desk.putBack(records[2])  // Steps 6 to 8
        #expect(try desk.library.laneNames("JP") == lanesBefore)
        #expect(try desk.library.items == cards)
        try desk.putBack(records[3])  // Step 9
        let withLabel = try desk.library
        try desk.putBack(records[4])  // Step 10
        let jp = try desk.library.keyed("JP").id
        #expect(try desk.library.modules(in: jp).isEmpty)
        #expect(try !desk.library.tags(in: jp).map(\.name).contains("Kanji"))
        #expect(try desk.library.boardHistory.count == 5)
        #expect(withLabel.tags(in: jp).map(\.name).contains("Kanji"))
    }

    @Test func stepsTwelveAndThirteen() throws {
        let desk = try Desk(sample: true)
        defer { desk.remove() }
        try desk.agent("set_lanes", #"{"project":"WEB","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Waiting","status":"doing"},{"name":"Done","status":"done"}]}"#)
        try desk.agent("set_lanes", #"{"project":"WEB","lanes":[{"name":"Backlog","status":"backlog"},{"name":"Next","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Waiting","status":"doing"},{"name":"Done","status":"done"}]}"#)
        let records = try desk.library.boardHistory
        #expect(records.count == 2)
        #expect(records[0].removes == ["Waiting"])
        #expect(try desk.refusal(records[0]) == "The project's lanes have changed since, so this can't be put back.")
    }

    @Test func stepsTwentyOneToTwentyFour() throws {
        let desk = try Desk(sample: true)
        defer { desk.remove() }
        try desk.agent("create_project", #"{"name":"**Bold** [link](https://example.com)","key":"MD"}"#)
        let record = try #require(desk.library.boardHistory.last)
        #expect(record.summary == "Created the project “**Bold** [link](https://example.com)”")

        let id = record.projectID
        let file = try desk.store.export(desk.library, only: id)  // Step 22
        _ = try desk.store.edit { $0.deleteProject(id) }  // Step 23
        #expect(try desk.library.boardHistory.isEmpty)
        let incoming = try desk.store.read(export: file)  // Step 24
        _ = try desk.store.edit { $0.merge(incoming) }
        #expect(try desk.library.project(id) != nil)
        #expect(try desk.library.boardHistory == [record])
    }
}

@Suite struct NoLaneSurvives {
    /// Every lane a record's put back would remove is one it has to empty: none of the current lanes is in the old list.
    @Test func everyItemLandsInARestoredLane() throws {
        let desk = try Desk()
        defer { desk.remove() }
        try desk.agent("create_project", #"{"name":"Swap","key":"SWP","lanes":[{"name":"Only","status":"todo"}]}"#)
        try desk.agent("create_items", #"{"project":"SWP","items":[{"title":"one"},{"title":"two"}]}"#)
        try desk.agent("set_lanes", #"{"project":"SWP","lanes":[{"name":"Other","status":"doing"}]}"#)
        let record = try #require(desk.library.boardHistory.last)
        let project = try desk.library.keyed("SWP").id
        guard case let .lanes(old, new, _) = record.content else { Issue.record("Not a lanes record."); return }
        #expect(Set(old.map(\.id)).isDisjoint(with: new.map(\.id)))
        #expect(record.removes == ["Other"])

        // Since the change: one is claimed, and one arrives.
        try desk.agent("claim_item", #"{"id":"SWP-1"}"#)
        try desk.agent("create_items", #"{"project":"SWP","items":[{"title":"three"}]}"#)
        let history = try desk.library.history.count

        try desk.putBack(record)

        let library = try desk.library
        #expect(library.lanes(in: project).map(\.id) == old.map(\.id))
        let items = library.items.sorted { $0.number < $1.number }
        #expect(items.map(\.laneID) == Array(repeating: old[0].id, count: 3))
        #expect(items.map(\.status) == [.todo, .todo, .todo])
        #expect(Set(items.map(\.sortOrder)).count == 3)
        // The claim made after the change is kept.
        #expect(items[0].agent == "hand-test")
        let added = library.history.dropFirst(history)
        #expect(added.allSatisfy { $0.actor.isEmpty && $0.field == "status" })
        #expect(Set(added.map(\.itemID)) == Set(items.map(\.id)))
    }
}

/// An arguments object every tool accepts, so that a refusal can only be about the file.
private let everyTool: [String: JSONValue] = [
    "list_projects": [:], "list_items": [:], "next_item": [:],
    "get_item": ["id": "OB-1"], "search_items": ["query": "a"], "view_image": ["id": "OB-1", "image": "1"],
    "create_items": ["project": "OB", "items": [["title": "New"]]], "update_item": ["id": "OB-1", "title": "New"],
    "edit_link": ["id": "OB-1", "link": "example.com"], "attach_image": ["id": "OB-1", "path": "/nowhere.png"],
    "rename_image": ["id": "OB-1", "image": "1", "name": "New"], "claim_item": ["id": "OB-1"],
    "release_item": ["id": "OB-1"], "archive_item": ["id": "OB-1"], "delete_item": ["id": "OB-1"],
    "restore_item": ["id": "OB-1"], "create_project": ["name": "New"], "archive_project": ["project": "OB"],
    "delete_project": ["project": "OB"], "restore_project": ["project": "OB"],
    "set_lanes": ["project": "OB", "lanes": [["name": "Only", "status": "todo"]]],
    "create_label": ["project": "OB", "name": "New"], "create_module": ["project": "OB", "name": "New"],
]

@Suite struct AServerAndANewerFile {
    @Test func theTableHoldsEveryTool() {
        #expect(everyTool.keys.sorted() == Tools.all.map(\.name).sorted())
    }

    /// What a server says to a file one format above its own. A wave 1 server meets format 16 the same way.
    @Test(arguments: Tools.all.map(\.name))
    func everyToolRefusesAndChangesNothing(_ tool: String) throws {
        let desk = try Desk()
        defer { desk.remove() }
        let data = Data(#"{"format":"openboard","version":17,"projects":[],"tasks":[]}"#.utf8)
        try data.write(to: desk.store.file)
        let answer = try desk.result(tool, #require(everyTool[tool]))
        #expect(answer["isError"] == true)
        guard case .array(let content)? = answer["content"] else { Issue.record("No content."); return }
        #expect(content.first?["text"]?.text == "This file is from a newer OpenBoard (format 17).")
        #expect(try Data(contentsOf: desk.store.file) == data)
    }
}

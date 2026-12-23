import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

private let advice = "Tell the user. Don't create, move or restore any file yourself."

/// A server on a board of its own: project "Site" (SIT) with SIT-1.
private final class Desk {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    lazy var store = Store(folder: folder)
    lazy var server = Server(store: store)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func makeBoard() throws {
        _ = send("tools/call", ["name": "create_project", "arguments": ["name": "Site"]])
        _ = send("tools/call", ["name": "create_items", "arguments": ["project": "SIT", "items": [["title": "One"]]]])
        #expect(try store.load().library.items.count == 1)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func send(_ method: String, _ params: JSONValue) -> JSONValue {
        let request: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": .string(method), "params": params]
        let line = String(decoding: try! JSONEncoder().encode(request), as: UTF8.self)
        return try! JSONDecoder().decode(JSONValue.self, from: Data(server.reply(to: line)!.utf8))
    }

    func answer(_ tool: String, _ arguments: JSONValue) -> (isError: Bool, text: String) {
        let result = send("tools/call", ["name": .string(tool), "arguments": arguments])["result"]
        guard case .array(let content)? = result?["content"] else { return (true, "") }
        return (result?["isError"] == true, content.first?["text"]?.text ?? "")
    }

    func tree() throws -> [String: Data] {
        var found: [String: Data] = [:]
        for name in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
            found[name] = (try? Data(contentsOf: folder.appending(path: name))) ?? Data()
        }
        return found
    }
}

/// Arguments each tool accepts. A tool without an entry fails the test.
private func arguments(image: String) -> [String: JSONValue] {
    let item: JSONValue = ["id": "SIT-1"], project: JSONValue = ["project": "SIT"]
    return [
        "list_projects": [:], "list_items": [:], "next_item": [:], "get_item": item,
        "search_items": ["query": "One"], "create_items": ["project": "SIT", "items": [["title": "Two"]]],
        "update_item": ["id": "SIT-1", "title": "Two"], "edit_link": ["id": "SIT-1", "link": "a", "title": "b"],
        "view_image": ["id": "SIT-1", "image": "1"], "attach_image": ["id": "SIT-1", "path": .string(image)],
        "rename_image": ["id": "SIT-1", "image": "1", "name": "b"], "claim_item": item, "release_item": item,
        "archive_item": item, "delete_item": item, "restore_item": item, "create_project": ["name": "Other"],
        "archive_project": project, "delete_project": project, "restore_project": project,
        "set_lanes": ["project": "SIT", "lanes": [["name": "Todo", "status": "todo"]]],
        "create_label": ["project": "SIT", "name": "Bug"], "create_module": ["project": "SIT", "name": "Epic"],
    ]
}

@Suite struct ToolsOnAMissingBoard {
    /// Once with a server that had loaded the board, and once with one that starts on what is left of it.
    @Test(arguments: [true, false]) func everyToolRefusesAndWritesNothing(loaded: Bool) throws {
        let desk = try Desk()
        if loaded {
            try desk.makeBoard()
            try FileManager.default.removeItem(at: desk.store.file)
        } else {
            let backups = desk.folder.appending(path: "Backups")
            try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: backups.appending(path: "Library 2026-01-01.json"))
        }
        let image = desk.folder.appending(path: "shot.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: image)
        let before = try desk.tree()
        let table = arguments(image: image.path)

        for tool in Tools.all {
            let given = try #require(table[tool.name], "No arguments for \(tool.name)")
            let answer = desk.answer(tool.name, given)
            #expect(answer.isError, "\(tool.name)")
            #expect(answer.text.contains("can't find its board file"), "\(tool.name): \(answer.text)")
            #expect(answer.text.hasSuffix(advice), "\(tool.name): \(answer.text)")
            #expect(!answer.text.contains(NSHomeDirectory() + "/"), "\(tool.name)")
        }
        #expect(try desk.tree() == before)
    }

    /// A server whose only call was a refused write has still seen the board.
    @Test func aRefusedWriteRemembersThatThereWasABoard() throws {
        let desk = try Desk()
        #expect(!desk.answer("create_project", ["name": "Site"]).isError)
        desk.server = Server(store: desk.store)
        #expect(desk.answer("claim_item", ["id": "SIT-9"]).isError)
        // One save, so there is no backup and no image to tell of the board.
        #expect(try FileManager.default.contentsOfDirectory(atPath: desk.store.backups.path).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: desk.folder.appending(path: "Images").path))
        try FileManager.default.removeItem(at: desk.store.file)

        let answer = desk.answer("create_project", ["name": "Other"])

        #expect(answer.isError && answer.text.contains("can't find its board file"), "\(answer.text)")
        #expect(!FileManager.default.fileExists(atPath: desk.store.file.path))
    }

    @Test func timesAtTheEndsOfTheRangeDoNotStopGetItemWithHistory() throws {
        let desk = try Desk()
        try desk.makeBoard()
        for time in ["-9223372036854775808", "9223372036854775807"] {
            var text = try String(contentsOf: desk.store.file, encoding: .utf8)
            for key in ["created_at", "at", "exported_at"] {
                text = text.replacingOccurrences(of: "\"\(key)\" : [-0-9]+", with: "\"\(key)\" : \(time)", options: .regularExpression)
            }
            try Data(text.utf8).write(to: desk.store.file, options: .atomic)
            let read = desk.answer("get_item", ["id": "SIT-1", "history": true])
            #expect(!read.isError && read.text.contains("\"history\""), "\(read.text)")
            let edit = desk.answer("update_item", ["id": "SIT-1", "title": .string("Then \(time)"), "append_notes": "More"])
            #expect(!edit.isError, "\(edit.text)")
        }
    }
}

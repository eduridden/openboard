import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// A server on a board of its own: project "Personal Website" (PW) with a Bug label and PW-1 to PW-3 in Backlog.
private final class Desk {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    lazy var store = Store(folder: folder)
    lazy var server = Server(store: store)

    init() throws {
        _ = send("initialize", ["protocolVersion": "2025-06-18", "clientInfo": ["name": "claude-code"]])
        _ = try call("create_project", ["name": "Personal Website"])
        _ = try call("create_label", ["project": "PW", "name": "Bug"])
        _ = try call("create_items", ["project": "pw", "items": [["title": "One"], ["title": "Two"], ["title": "Three"]]])
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func send(_ method: String, _ params: JSONValue, on other: Server? = nil) -> JSONValue {
        let request: JSONValue = ["jsonrpc": "2.0", "id": 7, "method": .string(method), "params": params]
        let line = String(decoding: try! JSONEncoder().encode(request), as: UTF8.self)
        return try! JSONDecoder().decode(JSONValue.self, from: Data((other ?? server).reply(to: line)!.utf8))
    }

    /// The tool's answer. Throws the message when it refuses.
    func call(_ tool: String, _ arguments: JSONValue = [:], on other: Server? = nil) throws -> JSONValue {
        let result = send("tools/call", ["name": .string(tool), "arguments": arguments], on: other)["result"]
        guard case .array(let content)? = result?["content"], let text = content.first?["text"]?.text else { throw BoardError("No content") }
        if result?["isError"] == true { throw BoardError(text) }
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    func refusal(_ tool: String, _ arguments: JSONValue, on other: Server? = nil) -> String {
        do { _ = try call(tool, arguments, on: other); return "" } catch { return error.localizedDescription }
    }

    func ids(_ answer: JSONValue) -> [String] {
        guard case .array(let items)? = answer["items"] else { return [] }
        return items.compactMap { $0["id"]?.text }
    }

    var library: Library { get throws { try store.load().library } }
}

@Suite struct Protocols {
    @Test func appsWithTheHandshake() throws {
        let desk = try Desk()
        let hello = desk.send("initialize", ["protocolVersion": "2025-06-18"])["result"]
        #expect(hello?["protocolVersion"] == "2025-06-18" && hello?["serverInfo"]?["name"] == "openboard")
        #expect(desk.send("initialize", ["protocolVersion": "2031-01-01"])["result"]?["protocolVersion"] == "2025-11-25")
        #expect(desk.server.reply(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
        let tools = desk.send("tools/list", [:])["result"]
        #expect(tools?["tools"] != nil && tools?["resultType"] == nil)
        #expect(desk.send("ping", [:])["result"] == [:])
    }

    @Test func appsWithoutTheHandshake() throws {
        let desk = try Desk()
        func meta(_ version: String) -> JSONValue {
            ["_meta": ["io.modelcontextprotocol/protocolVersion": .string(version),
                       "io.modelcontextprotocol/clientInfo": ["name": "antigravity"]]]
        }
        let found = desk.send("server/discover", meta("2026-07-28"))["result"]
        #expect(found?["supportedVersions"] == ["2026-07-28"] && found?["resultType"] == "complete")
        let tools = desk.send("tools/list", meta("2026-07-28"))["result"]
        #expect(tools?["cacheScope"] == "private" && tools?["ttlMs"] != nil && tools?["resultType"] == "complete")
        #expect(desk.send("tools/list", meta("1900-01-01"))["error"]?["code"] == -32022)
    }

    @Test func badMessages() throws {
        let desk = try Desk()
        #expect(desk.server.reply(to: "nonsense")?.contains("-32700") == true)
        #expect(desk.server.reply(to: "") == nil)
        #expect(desk.send("resources/list", [:])["error"]?["code"] == -32601)
        #expect(desk.send("tools/call", ["name": "no_such_tool"])["error"]?["code"] == -32602)
    }

    @Test func everyToolIsDescribed() {
        #expect(Set(Tools.all.map(\.name)).count == Tools.all.count)
        for tool in Tools.all { #expect(tool.required.allSatisfy { tool.fields[$0] != nil }, "\(tool.name)") }
    }
}

@Suite struct Work {
    @Test func aWholePieceOfWork() throws {
        let desk = try Desk()
        #expect(try desk.call("next_item")["item"] == .null)
        _ = try desk.call("update_item", ["id": "PW-2", "lane": "todo", "priority": "high", "labels": ["bug"], "due": "2027-01-05"])
        _ = try desk.call("update_item", ["id": "PW-1", "lane": "To Do"])
        #expect(try desk.call("next_item")["item"]?["id"] == "PW-2")

        let claimed = try desk.call("claim_item", ["id": "pw-2"])
        #expect(claimed["lane"] == "In Progress" && claimed["claimed_by"] == "claude-code")
        #expect(try desk.call("next_item")["item"]?["id"] == "PW-1")
        _ = try desk.call("update_item", ["id": "PW-2", "append_notes": "Started."])
        let done = try desk.call("update_item", ["id": "PW-2", "append_notes": "Finished.", "lane": "done"])
        #expect(done["notes"] == "Started.\n\nFinished." && done["status"] == "done" && done["claimed_by"] == nil)

        #expect(desk.ids(try desk.call("list_items", ["project": "PW"])) == ["PW-3", "PW-1"])
        #expect(desk.ids(try desk.call("list_items", ["lane": "done"])) == ["PW-2"])
        #expect(desk.ids(try desk.call("list_items", ["label": "Bug", "include_done": true])) == ["PW-2"])
        #expect(desk.ids(try desk.call("search_items", ["query": "finished"])) == ["PW-2"])

        let item = try #require(desk.library.items.first { $0.number == 2 })
        let history = try desk.library.history(of: item.id)
        #expect(history.allSatisfy { $0.actor == "claude-code" })
        #expect(history.filter { $0.field == "notes" }.count == 2)
        guard case .array(let entries)? = try desk.call("get_item", ["id": "PW-2", "history": true])["history"] else { throw BoardError("") }
        #expect(entries.count == history.count && entries[0]["by"] == "claude-code")
    }

    @Test func claimsKeepAgentsApart() throws {
        let desk = try Desk()
        let other = Server(store: desk.store)
        _ = desk.send("initialize", ["clientInfo": ["name": "antigravity"]], on: other)
        let sameApp = Server(store: desk.store)
        _ = desk.send("initialize", ["clientInfo": ["name": "claude-code"]], on: sameApp)
        _ = try desk.call("claim_item", ["id": "PW-1"])
        _ = try desk.call("claim_item", ["id": "PW-1"])
        #expect(desk.refusal("claim_item", ["id": "PW-1"], on: other).hasPrefix("“claude-code” has claimed “PW-1”"))
        #expect(desk.refusal("claim_item", ["id": "PW-1"], on: sameApp).hasPrefix("Another claude-code conversation"))
        #expect(try desk.call("claim_item", ["id": "PW-1", "force": true], on: other)["claimed_by"] == "antigravity")
        #expect(desk.refusal("claim_item", ["id": "PW-1"]).hasPrefix("“antigravity” has"))
        let released = try desk.call("release_item", ["id": "PW-1", "lane": "todo"], on: other)
        #expect(released["claimed_by"] == nil && released["status"] == "todo")
    }

    @Test func refusalsSayWhatToDoAndChangeNothing() throws {
        let desk = try Desk()
        let before = try desk.library
        #expect(desk.refusal("list_items", ["project": "NOPE"]) == "There is no project NOPE. Projects: “PW” (“Personal Website”).")
        #expect(desk.refusal("update_item", ["id": "PW-1", "lane": "Review"]).hasSuffix("Lanes: “Backlog”, “To Do”, “In Progress”, “Done”."))
        #expect(desk.refusal("update_item", ["id": "PW-1", "title": "New", "add_labels": ["Nope"]]).hasSuffix("Labels: “Bug”."))
        #expect(desk.refusal("update_item", ["id": "PW-1", "status": "done"]).hasPrefix("There is no argument status."))
        #expect(desk.refusal("update_item", ["id": "PW-1", "due": "soon"]).contains("YYYY-MM-DD"))
        #expect(desk.refusal("update_item", ["id": "PW-1", "priority": "huge"]).hasPrefix("priority is one of: none"))
        #expect(desk.refusal("update_item", ["id": "PW-9"]).hasPrefix("There is no item PW-9."))
        #expect(desk.refusal("create_items", ["project": "PW", "items": [["title": "Good"], ["title": " "]]]) != "")
        #expect(try desk.library == before)
    }

    @Test(.enabled(if: getuid() != 0))
    func aReadErrorTellsTheAgentToLeaveTheFileAlone() throws {
        let desk = try Desk()
        let advice = "Tell the user. Don't open or change the file yourself."
        #expect(!desk.refusal("get_item", ["id": "PW-9"]).contains(advice))

        // A server that hasn't read the file yet, as one that reads it again would.
        let fresh = Server(store: desk.store)
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: desk.store.file.path)
        defer { try? files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: desk.store.file.path) }
        for (tool, arguments) in [("list_projects", [:]), ("create_label", ["project": "PW", "name": "New"])] as [(String, JSONValue)] {
            let refusal = desk.refusal(tool, arguments, on: fresh)
            #expect(refusal.hasPrefix("OpenBoard can't read "), "\(tool): \(refusal)")
            #expect(refusal.hasSuffix(advice), "\(tool): \(refusal)")
        }
    }

    @Test func clearingFields() throws {
        let desk = try Desk()
        _ = try desk.call("create_module", ["project": "PW", "name": "Launch"])
        let set = try desk.call("update_item", ["id": "PW-1", "due": "2027-01-05", "module": "launch", "add_labels": ["Bug"], "notes": "x"])
        #expect(set["due"] == "2027-01-05" && set["module"] == "Launch" && set["labels"] == ["Bug"])
        let cleared = try desk.call("update_item", ["id": "PW-1", "due": "", "module": "", "remove_labels": ["bug"], "notes": ""])
        #expect(cleared["due"] == nil && cleared["module"] == nil && cleared["labels"] == nil && cleared["notes"] == "")
    }

    @Test func archivingAndRestoring() throws {
        let desk = try Desk()
        #expect(try desk.call("archive_item", ["id": "PW-1"])["archived"] == true)
        #expect(desk.ids(try desk.call("list_items")) == ["PW-2", "PW-3"])
        #expect(desk.ids(try desk.call("list_items", ["archived": true])) == ["PW-1"])
        #expect(desk.refusal("update_item", ["id": "PW-1", "title": "x"]).contains("restore_item"))
        #expect(try desk.call("restore_item", ["id": "PW-1"])["archived"] == nil)
    }

    @Test func archivingAndRestoringAProject() throws {
        let desk = try Desk()
        let archived = try desk.call("archive_project", ["project": "PW"])
        #expect(archived["archived"] == true)
        #expect(try desk.call("list_projects")["projects"] == [])
        #expect(try desk.call("list_projects", ["archived": true])["projects"] == [archived])
        #expect(desk.refusal("list_items", ["project": "PW"]).contains("restore_project"))
        #expect(try desk.library.items.count == 3)
        #expect(try desk.call("restore_project", ["project": "personal website"])["archived"] == nil)
        #expect(desk.ids(try desk.call("list_items")) == ["PW-1", "PW-2", "PW-3"])
        #expect(desk.refusal("restore_project", ["project": "PW"]).contains("isn't archived"))
    }

    @Test func deletingArchives() throws {
        let desk = try Desk()
        for _ in 1...2 {
            let item = try desk.call("delete_item", ["id": "PW-1"])
            #expect(item["archived"] == true && item["message"]?.text?.contains("not deleted") == true)
        }
        #expect(desk.ids(try desk.call("list_items", ["archived": true])) == ["PW-1"])
        #expect(try desk.call("restore_item", ["id": "PW-1"])["archived"] == nil)

        for _ in 1...2 {
            let project = try desk.call("delete_project", ["project": "PW"])
            #expect(project["archived"] == true && project["message"]?.text?.contains("not deleted") == true)
        }
        #expect(try desk.library.projects.count == 1 && desk.library.items.count == 3)
        _ = try desk.call("restore_project", ["project": "PW"])
        #expect(Set(desk.ids(try desk.call("list_items"))) == ["PW-1", "PW-2", "PW-3"])
    }

    @Test func seesWhatThePersonChanges() throws {
        let desk = try Desk()
        try desk.store.edit { library in
            var item = library.items[0]
            item.title = "Renamed in the app"
            try library.update(item)
        }
        #expect(try desk.call("get_item", ["id": "PW-1"])["title"] == "Renamed in the app")
    }

    @Test func laneManagement() throws {
        let desk = try Desk()
        _ = try desk.call("update_item", ["id": "PW-2", "lane": "To Do"])
        _ = try desk.call("update_item", ["id": "PW-3", "lane": "Done"])

        let standardLanes: JSONValue = [
            ["name": "Backlog", "status": "backlog"],
            ["name": "Ready", "status": "todo"],
            ["name": "In Progress", "status": "doing"],
            ["name": "Testing / QA", "status": "doing"],
            ["name": "Ready to Deploy", "status": "doing"],
            ["name": "Deployed", "status": "done"],
        ]

        let updated = try desk.call("set_lanes", ["project": "PW", "lanes": standardLanes])
        #expect(updated["lanes"] == [
            ["name": "Backlog", "status": "backlog", "items": 1],
            ["name": "Ready", "status": "todo", "items": 1],
            ["name": "In Progress", "status": "doing", "items": 0],
            ["name": "Testing / QA", "status": "doing", "items": 0],
            ["name": "Ready to Deploy", "status": "doing", "items": 0],
            ["name": "Deployed", "status": "done", "items": 1],
        ])
        #expect(try desk.call("get_item", ["id": "PW-2"])["lane"] == "Ready")
        #expect(try desk.call("get_item", ["id": "PW-3"])["lane"] == "Deployed")

        // Collapsing extra doing lanes migrates their items (active and archived) safely into the kept doing lane.
        _ = try desk.call("update_item", ["id": "PW-2", "lane": "Testing / QA"])
        _ = try desk.call("archive_item", ["id": "PW-2"])
        let collapsed = try desk.call("set_lanes", [
            "project": "PW",
            "lanes": [
                ["name": "Backlog", "status": "backlog"],
                ["name": "Ready", "status": "todo"],
                ["name": "Building", "status": "doing"],
                ["name": "Deployed", "status": "done"],
            ],
        ])
        #expect(collapsed["lanes"] == [
            ["name": "Backlog", "status": "backlog", "items": 1],
            ["name": "Ready", "status": "todo", "items": 0],
            ["name": "Building", "status": "doing", "items": 0],
            ["name": "Deployed", "status": "done", "items": 1],
        ])
        #expect(try desk.call("get_item", ["id": "PW-2"])["lane"] == "Building")

        // create_project accepts custom lanes in one call.
        let created = try desk.call("create_project", ["name": "Web App", "key": "WEB", "lanes": standardLanes])
        if case .array(let lanes)? = created["lanes"] {
            #expect(lanes.count == 6)
        } else {
            Issue.record("Expected lanes array on created project")
        }
        #expect(desk.refusal("set_lanes", [
            "project": "WEB",
            "lanes": [["name": "One", "status": "todo"], ["name": "one", "status": "doing"]],
        ]).contains("Duplicate"))
        #expect(desk.refusal("set_lanes", [
            "project": "WEB",
            "lanes": [["name": "Bad", "status": "review"]],
        ]).contains("status"))
    }

    @Test func links() throws {
        let desk = try Desk()
        let made = try desk.call("create_items", ["project": "PW", "items": [["title": "Four", "links": [["url": "example.com", "title": "Home"]]]]])
        guard case .array(let created)? = made["created"] else { throw BoardError("") }
        #expect(created[0]["link_count"] == 1)
        let added = try desk.call("update_item", ["id": "PW-4", "add_links": [["url": "https://example.org/a"]]])
        #expect(added["links"] == [["title": "Home", "url": "https://example.com"], ["url": "https://example.org/a"]])
        _ = try desk.call("edit_link", ["id": "PW-4", "link": "home", "url": "example.net"])
        let edited = try desk.call("edit_link", ["id": "PW-4", "link": "example.org/a", "title": "Second"])
        #expect(edited["links"] == [["title": "Home", "url": "https://example.net"], ["title": "Second", "url": "https://example.org/a"]])
        #expect(desk.refusal("edit_link", ["id": "PW-4", "link": "Second", "url": "example.net"]).contains("already has"))
        #expect(desk.refusal("edit_link", ["id": "PW-4", "link": "nope"]).hasSuffix("Links: “https://example.net”, “https://example.org/a”."))
        #expect(desk.refusal("update_item", ["id": "PW-4", "add_links": [["url": "file:///etc/hosts"]]]).contains("isn't a web address"))
    }

    @Test func images() throws {
        let desk = try Desk()
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
        let file = desk.folder.appending(path: "shot.png"), text = desk.folder.appending(path: "secret.png")
        try png.write(to: file)
        try Data("not an image".utf8).write(to: text)
        #expect(try desk.call("attach_image", ["id": "PW-1", "path": .string(file.path)])["images"] == [["name": "shot.png", "number": 1]])
        #expect(try desk.call("rename_image", ["id": "PW-1", "image": "1", "name": "Before"])["images"] == [["name": "Before", "number": 1]])
        let shown = desk.send("tools/call", ["name": "view_image", "arguments": ["id": "PW-1", "image": "before"]])["result"]?["content"]
        #expect(shown == [["type": "image", "data": .string(png.base64EncodedString()), "mimeType": "image/png"]])
        #expect(desk.refusal("attach_image", ["id": "PW-1", "path": .string(text.path)]).contains("isn't an image"))
        #expect(desk.refusal("attach_image", ["id": "PW-1", "path": .string(desk.folder.path)]).hasPrefix("There is no file"))
        #expect(desk.refusal("view_image", ["id": "PW-1", "image": "2"]).hasSuffix("Images: “Before”."))
        #expect(try desk.library.history(of: desk.library.items[0].id).filter { $0.field == "image" }.count == 2)
    }
}

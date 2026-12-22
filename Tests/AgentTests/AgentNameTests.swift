import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// How an agent's app says who it is: once in the handshake, or in `_meta` on every request.
private enum Form: String, CaseIterable, Sendable { case handshake, meta }

/// A name as an app sends it, and what the history should then say.
private struct Sent: Sendable {
    let name: String?
    let recorded: String
}

private let sentNames = [
    Sent(name: nil, recorded: Tools.standIn),
    Sent(name: "", recorded: Tools.standIn),
    Sent(name: "   ", recorded: Tools.standIn),
    Sent(name: "\u{200B}", recorded: Tools.standIn),
    Sent(name: "two\nlines", recorded: "two lines"),
    Sent(name: "The User", recorded: Tools.standIn),
    Sent(name: " the\u{200B}  user ", recorded: Tools.standIn),
    // Names that would look blank: no letter and no digit.
    Sent(name: "\u{2800}", recorded: Tools.standIn),
    Sent(name: "\u{301}", recorded: Tools.standIn),
    Sent(name: "\u{E000}", recorded: Tools.standIn),
    // A private-use character draws as nothing, so this would draw as "the user".
    Sent(name: "the\u{E000}user", recorded: Tools.standIn),
    // One letter or digit is enough, in any script, and its marks stay with it.
    Sent(name: "Zoe\u{301}", recorded: "Zoe\u{301}"),
    Sent(name: "\u{4EE3}\u{7406}", recorded: "\u{4EE3}\u{7406}"),
    Sent(name: "7", recorded: "7"),
]

/// One agent's connection to a server.
private final class Agent {
    let server: Server
    let form: Form
    var name: String?

    /// `name` is the first the server ever sees.
    init(_ store: Store, _ form: Form, _ name: String?) {
        (server, self.form, self.name) = (Server(store: store), form, name)
        introduce()
    }

    /// Sends the handshake, again for an app whose name has changed. The `_meta` form carries the name anyway.
    func introduce() {
        guard form == .handshake else { return }
        _ = send("initialize", ["protocolVersion": "2025-06-18", "clientInfo": .object(clientInfo)])
    }

    private var clientInfo: [String: JSONValue] { name.map { ["name": .string($0)] } ?? [:] }

    private func send(_ method: String, _ params: [String: JSONValue]) -> JSONValue {
        var params = params
        if form == .meta {
            params["_meta"] = [
                "io.modelcontextprotocol/protocolVersion": .string(Server.current),
                "io.modelcontextprotocol/clientInfo": .object(clientInfo),
            ]
        }
        let request: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": .string(method), "params": .object(params)]
        let line = String(decoding: try! JSONEncoder().encode(request), as: UTF8.self)
        return try! JSONDecoder().decode(JSONValue.self, from: Data(server.reply(to: line)!.utf8))
    }

    /// The tool's answer. Throws the message when it refuses.
    @discardableResult
    func call(_ tool: String, _ arguments: JSONValue) throws -> JSONValue {
        let result = send("tools/call", ["name": .string(tool), "arguments": arguments])["result"]
        guard case .array(let content)? = result?["content"], let text = content.first?["text"]?.text else { throw BoardError("No content") }
        if result?["isError"] == true { throw BoardError(text) }
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }
}

/// A board set up by the user: project "Names" (NAM) with NAM-1 in Backlog.
private struct NamesBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store
    let picture: String

    init() throws {
        store = Store(folder: folder)
        try store.edit { library in
            let project = try library.addProject(name: "Names", key: "NAM")
            try library.add(WorkItem(projectID: project.id, title: "One"))
        }
        let png = folder.appending(path: "shot.png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
            .write(to: png)
        picture = png.path
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    var library: Library { get throws { try store.load().library } }
}

@Suite struct AgentNames {
    @Test(arguments: Form.allCases, sentNames)
    private func everyWriteIsRecordedUnderAName(_ form: Form, _ sent: Sent) throws {
        let board = try NamesBoard()
        defer { board.remove() }
        let agent = Agent(board.store, form, sent.name)
        // Every tool that leaves item history.
        let calls: [(String, JSONValue)] = [
            ("create_items", ["project": "NAM", "items": [["title": "Two"]]]),
            ("update_item", ["id": "NAM-1", "append_notes": "More.", "add_links": [["url": "example.com"]]]),
            ("edit_link", ["id": "NAM-1", "link": "example.com", "title": "Home"]),
            ("attach_image", ["id": "NAM-1", "path": .string(board.picture)]),
            ("rename_image", ["id": "NAM-1", "image": "1", "name": "Before"]),
            ("claim_item", ["id": "NAM-1"]),
            ("release_item", ["id": "NAM-1"]),
            ("archive_item", ["id": "NAM-1"]),
            ("restore_item", ["id": "NAM-1"]),
            ("delete_item", ["id": "NAM-1"]),
            ("set_lanes", ["project": "NAM", "lanes": [["name": "Soon", "status": "todo"]]]),
        ]
        for (tool, arguments) in calls {
            let before = try board.library.history.count
            let answer = try agent.call(tool, arguments)
            let entries = try board.library.history.dropFirst(before)
            #expect(!entries.isEmpty, "\(tool) left no history")
            #expect(entries.allSatisfy { $0.actor == sent.recorded }, "\(tool): \(entries.map(\.actor))")
            if tool == "claim_item" { #expect(answer["claimed_by"]?.text == sent.recorded) }
        }
        // NAM-1's history holds the user's own "created" entry and the agent's, and none of those says it was the user.
        guard case .array(let history)? = try agent.call("get_item", ["id": "NAM-1", "history": true])["history"] else {
            throw BoardError("No history")
        }
        let byAgent = history.filter { $0["field"] != "created" }
        #expect(!byAgent.isEmpty && byAgent.allSatisfy { $0["by"]?.text == sent.recorded })
    }

    @Test(arguments: Form.allCases)
    private func aRewriteByAnUnnamedAgentStaysApartFromTheUsers(_ form: Form) throws {
        let board = try NamesBoard()
        defer { board.remove() }
        try board.store.edit { library in
            var item = library.items[0]
            item.notes = "The user's notes."
            try library.update(item)
        }
        let users = try #require(board.library.history.last)
        try Agent(board.store, form, "").call("update_item", ["id": "NAM-1", "notes": "Rewritten."])
        let notes = try board.library.history.filter { $0.field == "notes" }
        #expect(notes.count == 2)
        #expect(notes.first == users)
        #expect(notes.last?.actor == Tools.standIn)
    }

    @Test(arguments: Form.allCases)
    private func anUnusableNameKeepsTheEarlierOne(_ form: Form) throws {
        let board = try NamesBoard()
        defer { board.remove() }
        let agent = Agent(board.store, form, "claude-code")
        try agent.call("update_item", ["id": "NAM-1", "append_notes": "One."])
        for name in ["", "The User", nil] {
            agent.name = name
            agent.introduce()
            try agent.call("update_item", ["id": "NAM-1", "append_notes": "Again."])
            #expect(try board.library.history.last?.actor == "claude-code")
        }
    }

    @Test(arguments: Form.allCases)
    private func aNewNameDoesNotLockAnAgentOutOfItsClaim(_ form: Form) throws {
        let board = try NamesBoard()
        defer { board.remove() }
        let agent = Agent(board.store, form, nil)
        #expect(try agent.call("claim_item", ["id": "NAM-1"])["claimed_by"]?.text == Tools.standIn)

        agent.name = "antigravity"
        agent.introduce()
        #expect(try agent.call("claim_item", ["id": "NAM-1"])["claimed_by"] == "antigravity")
        #expect(try agent.call("claim_item", ["id": "NAM-1"])["claimed_by"] == "antigravity")

        for name in ["antigravity", "other"] {
            #expect(throws: BoardError.self) { try Agent(board.store, form, name).call("claim_item", ["id": "NAM-1"]) }
        }
        // Once another agent has taken it over, the first may not take it back.
        try Agent(board.store, form, "other").call("claim_item", ["id": "NAM-1", "force": true])
        #expect(throws: BoardError.self) { try agent.call("claim_item", ["id": "NAM-1"]) }
    }
}

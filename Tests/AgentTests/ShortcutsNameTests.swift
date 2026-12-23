import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// "Shortcuts" is what the app's own actions are recorded as. An MCP agent can't take it, the same as it can't call
/// itself the user, and the board's own code still accepts it.
@Suite struct ShortcutsName {
    private func recordedActor(afterIntroducing name: String, viaMeta: Bool) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appending(path: newID())
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        try store.edit { library in
            let project = try library.addProject(name: "Names", key: "NAM")
            try library.add(WorkItem(projectID: project.id, title: "One"))
        }
        let server = Server(store: store)
        var params: [String: JSONValue] = [
            "name": "update_item", "arguments": ["id": "NAM-1", "append_notes": "More."],
        ]
        if viaMeta {
            params["_meta"] = [
                "io.modelcontextprotocol/protocolVersion": .string(Server.current),
                "io.modelcontextprotocol/clientInfo": ["name": .string(name)],
            ]
        } else {
            send(server, "initialize", ["protocolVersion": "2025-06-18", "clientInfo": ["name": .string(name)]])
        }
        send(server, "tools/call", params)
        let actors = try store.load().library.history.map(\.actor)
        return try #require(actors.last)
    }

    private func send(_ server: Server, _ method: String, _ params: [String: JSONValue]) {
        let request: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": .string(method), "params": .object(params)]
        _ = server.reply(to: String(decoding: try! JSONEncoder().encode(request), as: UTF8.self))
    }

    private static let refused = [
        "Shortcuts", "shortcuts", " SHORTCUTS ", "Short\u{200B}cuts", "Short cuts", "\u{FF33}hortcuts",
        "Sh\u{F6}rtcuts", "\u{405}hortcuts", "Shortcu\u{442}s", "Shortcuts\u{E000}",
        // Cut at 64 characters it reads as Shortcuts.
        "Shortcuts" + String(repeating: "\u{301}", count: 55) + "x",
    ]

    @Test(arguments: refused, [true, false])
    func anAgentCannotTakeTheName(_ name: String, _ viaMeta: Bool) throws {
        let actor = try recordedActor(afterIntroducing: name, viaMeta: viaMeta)
        #expect(actor == Tools.standIn)
    }

    @Test(arguments: ["Shortcuts Pro", "Shortcut", "claude-code", "Short cut sets"], [true, false])
    func otherNamesStayAsTheyAre(_ name: String, _ viaMeta: Bool) throws {
        let actor = try recordedActor(afterIntroducing: name, viaMeta: viaMeta)
        #expect(actor == name)
    }

    // The cut name ("Short" and 59 marks) does not read as Shortcuts; only the whole name the app sent does. This is the
    // whole-name branch of readsAsShortcuts.
    @Test(arguments: [true, false])
    func aNameThatReadsAsShortcutsOnlyWhole(_ viaMeta: Bool) throws {
        let whole = "Short" + String(repeating: "\u{301}", count: 60) + "cuts"
        // 64 is the length kept for an agent's name (private in BoardKit).
        #expect(whole.unicodeScalars.count > 64)
        let cut = String(String.UnicodeScalarView(whole.unicodeScalars.prefix(64)))
        #expect(!cut.lowercased().contains("cuts"))
        let actor = try recordedActor(afterIntroducing: whole, viaMeta: viaMeta)
        #expect(actor == Tools.standIn)
    }

    @Test func aRefusedNameKeepsTheEarlierOne() {
        var tools = Tools(store: Store(folder: FileManager.default.temporaryDirectory.appending(path: newID())))
        tools.introduce("claude-code")
        tools.introduce("Shortcuts")
        #expect(tools.agent == "claude-code")
    }

    @Test func theAppsOwnActionsStillRecordUnderTheName() {
        #expect(Library.usableName("Shortcuts") == "Shortcuts")
        #expect(Library.recordedName("Shortcuts") == "Shortcuts")
    }

    @Test func agentsAreToldNotToRunShortcuts() {
        #expect(Tools.instructions.contains("Do not run shortcuts to change the board; use these tools."))
    }
}

import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// An agent's name is cut to 64 unicode scalars (OBD-27): cut, not refused.
@Suite struct AgentNameLength {
    private static func repeated(_ text: String, _ count: Int) -> String { String(repeating: text, count: count) }

    /// The cut, the reading as the person and the letter check all hold for what is recorded, and recording it again
    /// changes nothing.
    private func recorded(_ name: String) -> String {
        let result = Library.recordedName(name)
        #expect(result.unicodeScalars.count <= 64)
        #expect(!result.isEmpty)
        #expect(result.unicodeScalars.last?.properties.isWhitespace == false)
        #expect(Library.recordedName(result) == result)
        return result
    }

    @Test func sixtyFourAreKeptAndTheRestCut() {
        let longest = Self.repeated("x", 64)
        #expect(recorded(longest) == longest)
        #expect(recorded(longest + "y") == longest)
        #expect(recorded("  " + longest + "y  ") == longest)
    }

    /// One "character" to Swift, however many marks it carries.
    @Test func scalarsAreCountedNotCharacters() {
        #expect(recorded("a" + Self.repeated("\u{301}", 5_000)).unicodeScalars.count == 64)
        #expect(recorded(Self.repeated("\u{1F600}", 100) + "a") == Library.unnamedAgent)
        #expect(recorded("a" + Self.repeated("\u{1F600}", 100)).unicodeScalars.count == 64)
    }

    @Test(arguments: [" ", "\t", "\n", "\u{2003}"])
    func aCutNeverLeavesWhitespaceAtTheEnd(_ space: String) {
        let start = Self.repeated("x", 63)
        #expect(recorded(start + space + "more") == start)
    }

    private static let refused: [String] = [
        // The whole reads as the person, though what is left after the cut doesn't.
        "the" + repeated(".", 70) + "user",
        "u" + repeated("\u{301}", 80) + "ser",
        // What is left after the cut reads as the person, though the whole doesn't.
        "you" + repeated(".", 61) + "tube",
        "user" + repeated(" .", 40) + "name",
        // What is left has no letter or digit.
        repeated(".", 64) + "abc",
    ]

    @Test(arguments: refused)
    func neitherTheWholeNorTheCutNameMayReadAsThePerson(_ name: String) {
        #expect(recorded(name) == Library.unnamedAgent)
    }

    @Test(arguments: ["a", ".", " ", "\u{301}", "\u{200B}", "\u{1F600}"])
    func aMegabyteNameIsQuick(_ unit: String) {
        let name = "ab" + Self.repeated(unit, 1_000_000 / unit.utf8.count) + "c"
        var result = ""
        let time = ContinuousClock().measure { result = Library.recordedName(name) }
        #expect(time < .seconds(5))
        #expect(result.unicodeScalars.count <= 64)
    }

    @Test func aClaimMadeThroughTheLibraryIsCutToo() throws {
        var library = Library()
        let project = try library.addProject(name: "Names", key: "NAM")
        let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
        try library.claim(id, by: Self.repeated("x", 100))
        #expect(library.item(id)?.agent == Self.repeated("x", 64))
    }

    /// The handshake and the `_meta` form: claim, item history and board record all carry the same cut name.
    @Test(arguments: [false, true])
    func theServerRecordsOneCutNameEverywhere(_ meta: Bool) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: newID())
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        try store.edit { library in
            let project = try library.addProject(name: "Names", key: "NAM")
            try library.add(WorkItem(projectID: project.id, title: "One"))
        }

        let server = Server(store: store)
        let clientInfo: JSONValue = ["name": .string("claude-code " + Self.repeated("x", 100))]
        let cut = "claude-code " + Self.repeated("x", 52)

        func send(_ method: String, _ params: [String: JSONValue]) throws -> JSONValue {
            var params = params
            if meta {
                params["_meta"] = [
                    "io.modelcontextprotocol/protocolVersion": .string(Server.current),
                    "io.modelcontextprotocol/clientInfo": clientInfo,
                ]
            }
            let request: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": .string(method), "params": .object(params)]
            let line = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
            return try JSONDecoder().decode(JSONValue.self, from: Data(#require(server.reply(to: line)).utf8))
        }
        func call(_ tool: String, _ arguments: JSONValue) throws -> JSONValue {
            let result = try send("tools/call", ["name": .string(tool), "arguments": arguments])["result"]
            guard case .array(let content)? = result?["content"], let text = content.first?["text"]?.text else {
                throw BoardError("No content")
            }
            if result?["isError"] == true { throw BoardError(text) }
            return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
        }
        if !meta { _ = try send("initialize", ["protocolVersion": "2025-06-18", "clientInfo": clientInfo]) }

        #expect(try call("claim_item", ["id": "NAM-1"])["claimed_by"]?.text == cut)
        // Its own claim is still its own.
        #expect(try call("claim_item", ["id": "NAM-1"])["claimed_by"]?.text == cut)
        _ = try call("set_lanes", ["project": "NAM", "lanes": [["name": "Soon", "status": "todo"]]])

        let library = try store.load().library
        #expect(library.items.first?.agent == cut)
        let byAgent = library.history.filter { !$0.actor.isEmpty }
        #expect(!byAgent.isEmpty && byAgent.allSatisfy { $0.actor == cut })
        #expect(library.boardHistory.map(\.actor) == [cut])
    }
}

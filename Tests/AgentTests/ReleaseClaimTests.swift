import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// Project "Release" (REL) with REL-1 and REL-2 in Backlog. Each `Tools` made here stands for one server process.
private struct ReleaseBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store

    init() throws {
        store = Store(folder: folder)
        var setUp = agent("setup")
        try call(&setUp, "create_project", ["name": "Release"])
        try call(&setUp, "create_items", ["project": "REL", "items": [["title": "One"], ["title": "Two"]]])
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    func agent(_ name: String) -> Tools {
        var tools = Tools(store: store)
        tools.introduce(name)
        return tools
    }

    @discardableResult
    func call(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) throws -> JSONValue {
        let tool = try #require(Tools.all.first { $0.name == name })
        let text = try #require(try tools.call(tool, arguments).first?["text"]?.text)
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    /// The message the call was refused with, or nothing when it went through.
    func refusal(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) -> String {
        do { try call(&tools, name, arguments); return "" } catch { return error.localizedDescription }
    }

    var bytes: Data { get throws { try Data(contentsOf: store.file) } }
    var library: Library { get throws { try store.load().library } }

    func item(_ number: Int) throws -> WorkItem { try #require(library.items.first { $0.number == number }) }

    /// The claim entries of an item's history, as old, new and who.
    func claims(_ number: Int) throws -> [[String]] {
        let id = try item(number).id
        return try library.history.filter { $0.itemID == id && $0.field == "agent" }.map { [$0.old, $0.new, $0.actor] }
    }
}

@Suite struct ReleasingAClaim {
    @Test(arguments: [("antigravity", "“claude-code” has claimed “REL-1”"), ("claude-code", "Another claude-code conversation")])
    func aClaimThisProcessDidNotMakeIsRefused(_ name: String, _ start: String) throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var owner = board.agent("claude-code"), other = board.agent(name)
        try board.call(&owner, "claim_item", ["id": "REL-1"])
        let bytes = try board.bytes, writes = other.actedWrites
        // With no lane, a lane, and a lane that doesn't exist: the claim is what is refused, and nothing moves.
        for arguments: JSONValue in [["id": "REL-1"], ["id": "REL-1", "lane": "todo"], ["id": "REL-1", "lane": "Nowhere"]] {
            let message = board.refusal(&other, "release_item", arguments)
            #expect(message.hasPrefix(start) && message.contains("force"), "\(message)")
        }
        #expect(try board.bytes == bytes)
        #expect(other.actedWrites == writes)
    }

    @Test(arguments: ["antigravity", "claude-code"])
    func forceEndsItAndRecordsBothNames(_ name: String) throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var owner = board.agent("claude-code"), other = board.agent(name)
        try board.call(&owner, "claim_item", ["id": "REL-1"])
        let answer = try board.call(&other, "release_item", ["id": "REL-1", "lane": "todo", "force": true])
        #expect(answer["claimed_by"] == nil && answer["status"] == "todo")
        #expect(try board.claims(1).last == ["claude-code", "", name])
    }

    @Test func itsOwnClaimIsReleasedAlsoUnderAnEarlierName() throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var agent = board.agent("claude-code")
        try board.call(&agent, "claim_item", ["id": "REL-1"])
        agent.introduce("renamed")
        #expect(try board.call(&agent, "release_item", ["id": "REL-1"])["claimed_by"] == nil)
    }

    @Test func anUnclaimedItemIsAsBefore() throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var agent = board.agent("claude-code")
        #expect(try board.call(&agent, "release_item", ["id": "REL-1", "lane": "todo"])["status"] == "todo")
        #expect(try board.claims(1).isEmpty)
    }

    @Test func aRefusalLeavesTheProcesssClaimsAsTheyWere() throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var first = board.agent("claude-code"), second = board.agent("claude-code")
        try board.call(&first, "claim_item", ["id": "REL-1"])
        try board.call(&second, "claim_item", ["id": "REL-2"])
        #expect(!board.refusal(&first, "release_item", ["id": "REL-2"]).isEmpty)
        #expect(!board.refusal(&first, "release_item", ["id": "REL-2"]).isEmpty)
        #expect(board.refusal(&first, "release_item", ["id": "REL-1"]).isEmpty)
        #expect(board.refusal(&second, "release_item", ["id": "REL-2"]).isEmpty)
    }
}

@Suite struct AReleaseThatFails {
    @Test func keepsTheOwnersClaim() throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var agent = board.agent("claude-code")
        try board.call(&agent, "claim_item", ["id": "REL-1"])
        let bytes = try board.bytes
        #expect(board.refusal(&agent, "release_item", ["id": "REL-1", "lane": "Nowhere"]).contains("has no lane Nowhere"))
        #expect(try board.bytes == bytes)
        #expect(try board.call(&agent, "release_item", ["id": "REL-1"])["claimed_by"] == nil)
    }
}

@Suite struct AClaimTakenOverUnderTheSameName {
    /// How the first claim ends before the second process claims under the same name.
    enum Ending: CaseIterable, Sendable { case theUser, force }

    @Test(arguments: Ending.allCases)
    func theFirstProcessNeedsForce(_ ending: Ending) throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var first = board.agent("claude-code"), second = board.agent("claude-code")
        try board.call(&first, "claim_item", ["id": "REL-1"])
        switch ending {
        case .theUser:
            let id = try board.item(1).id
            try board.store.edit { $0.release(id) }
        case .force:
            try board.call(&second, "release_item", ["id": "REL-1", "force": true])
        }
        try board.call(&second, "claim_item", ["id": "REL-1"])
        let bytes = try board.bytes
        #expect(!board.refusal(&first, "release_item", ["id": "REL-1"]).isEmpty)
        #expect(!board.refusal(&first, "claim_item", ["id": "REL-1"]).isEmpty)
        #expect(try board.bytes == bytes)
        #expect(board.refusal(&second, "release_item", ["id": "REL-1"]).isEmpty)
    }

    @Test func aForcedTakeoverIsRecordedAndEndsTheFirstClaim() throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var first = board.agent("claude-code"), second = board.agent("claude-code")
        try board.call(&first, "claim_item", ["id": "REL-1"])
        let count = try board.claims(1).count
        try board.call(&second, "claim_item", ["id": "REL-1", "force": true])
        #expect(try Array(board.claims(1).dropFirst(count))
            == [["claude-code", "", "claude-code"], ["", "claude-code", "claude-code"]])
        #expect(!board.refusal(&first, "release_item", ["id": "REL-1"]).isEmpty)
        #expect(!board.refusal(&first, "claim_item", ["id": "REL-1"]).isEmpty)
        #expect(board.refusal(&second, "release_item", ["id": "REL-1"]).isEmpty)
    }

    @Test(arguments: [false, true])
    func claimingItsOwnAgainChangesNothing(_ force: Bool) throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var agent = board.agent("claude-code")
        try board.call(&agent, "claim_item", ["id": "REL-1"])
        let bytes = try board.bytes
        try board.call(&agent, "claim_item", ["id": "REL-1", "force": .bool(force)])
        #expect(try board.bytes == bytes)
    }
}

@Suite struct AnAgentCalledLikeThePerson {
    @Test(arguments: ["user", "You", "the-user"])
    func isRecordedAsUnnamed(_ name: String) throws {
        let board = try ReleaseBoard()
        defer { board.remove() }
        var agent = board.agent(name)
        #expect(try board.call(&agent, "claim_item", ["id": "REL-1"])["claimed_by"]?.text == Tools.standIn)
        #expect(try board.claims(1) == [["", Tools.standIn, Tools.standIn]])
    }
}

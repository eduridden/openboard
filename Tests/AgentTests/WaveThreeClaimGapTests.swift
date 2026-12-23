import Foundation
import Testing
@testable import BoardKit
@testable import openboard_mcp

/// Project "Gap" (GAP) with GAP-1 and GAP-2 in Backlog. Each `Tools` stands for one server process.
private struct GapBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: "gap-claims-\(newID())")
    let store: Store

    init() throws {
        store = Store(folder: folder)
        var setUp = process("setup")
        try call(&setUp, "create_project", ["name": "Gap"])
        try call(&setUp, "create_items", ["project": "GAP", "items": [["title": "One"], ["title": "Two"]]])
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    func process(_ name: String) -> Tools {
        var tools = Tools(store: store)
        tools.introduce(name)
        return tools
    }

    @discardableResult
    func call(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) throws -> String {
        let tool = try #require(Tools.all.first { $0.name == name })
        return try #require(try tools.call(tool, arguments).first?["text"]?.text)
    }

    func refused(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) -> Bool {
        do { try call(&tools, name, arguments); return false } catch { return true }
    }

    var bytes: Data { get throws { try Data(contentsOf: store.file) } }
    var library: Library { get throws { try store.load().library } }
    var item: WorkItem { get throws { try #require(library.items.first { $0.number == 1 }) } }

    /// The user's "Put back" on the newest record, as the app does it.
    func userPutsBack() throws {
        try store.edit { library in
            let record = try #require(library.newestBoardChanges.first)
            try library.putBack(record)
        }
    }

    /// An agent changes what "In Progress" counts as. The record it leaves holds the claim of an item in that lane.
    func setInProgress(_ status: String) throws {
        var other = process("lane-changer")
        try call(&other, "set_lanes", ["project": "GAP", "lanes": [
            ["name": "Backlog", "status": "backlog"], ["name": "To Do", "status": "todo"],
            ["name": "In Progress", "status": .string(status)], ["name": "Done", "status": "done"],
        ]])
    }
}

@Suite struct TheReleaseCheckReadsTheNewestFile {
    /// The releasing process last saw the item unclaimed.
    @Test(arguments: ["release_item", "claim_item"]) func aClaimMadeSinceItLastReadIsRefused(tool: String) throws {
        let board = try GapBoard()
        defer { board.remove() }
        var late = board.process("claude-code"), owner = board.process("claude-code")
        try board.call(&late, "get_item", ["id": "GAP-1"])
        try board.call(&owner, "claim_item", ["id": "GAP-1"])
        let bytes = try board.bytes
        #expect(board.refused(&late, tool, ["id": "GAP-1"]))
        #expect(try board.bytes == bytes)
    }

    @Test func forceOnAnUnclaimedItemChangesNothing() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var agent = board.process("claude-code")
        let bytes = try board.bytes
        try board.call(&agent, "release_item", ["id": "GAP-1", "force": true])
        #expect(try board.bytes == bytes)
    }

    @Test(arguments: [JSONValue.string("true"), .int(1)]) func aForceThatIsNotAFlagDoesNotRelease(force: JSONValue) throws {
        let board = try GapBoard()
        defer { board.remove() }
        var owner = board.process("claude-code"), other = board.process("antigravity")
        try board.call(&owner, "claim_item", ["id": "GAP-1"])
        let bytes = try board.bytes
        #expect(board.refused(&other, "release_item", ["id": "GAP-1", "force": force]))
        #expect(try board.bytes == bytes)
    }

    @Test func aForcedReleaseWithABadLaneKeepsTheClaimForItsOwner() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var owner = board.process("claude-code"), other = board.process("antigravity")
        try board.call(&owner, "claim_item", ["id": "GAP-1"])
        let bytes = try board.bytes
        #expect(board.refused(&other, "release_item", ["id": "GAP-1", "lane": "Nowhere", "force": true]))
        #expect(try board.bytes == bytes)
        #expect(!board.refused(&owner, "release_item", ["id": "GAP-1"]))
    }

    @Test func manyProcessesAtOnceLeaveOneOwner() throws {
        let board = try GapBoard()
        defer { board.remove() }
        let store = board.store
        let claim = try #require(Tools.all.first { $0.name == "claim_item" })
        let release = try #require(Tools.all.first { $0.name == "release_item" })
        let processes = 8
        final class Seats: @unchecked Sendable {
            var tools: [Tools]
            var went: [Bool]
            let lock = NSLock()
            init(_ tools: [Tools]) { (self.tools, went) = (tools, Array(repeating: false, count: tools.count)) }
        }
        let seats = Seats((0..<processes).map { _ in
            var tools = Tools(store: store)
            tools.introduce("claude-code")
            return tools
        })

        func all(_ tool: Tools.Tool, only: @escaping @Sendable (Int) -> Bool) {
            DispatchQueue.concurrentPerform(iterations: processes) { index in
                guard only(index) else { return }
                var mine = seats.lock.withLock { seats.tools[index] }
                let went = (try? mine.call(tool, ["id": "GAP-1"])) != nil
                seats.lock.withLock { (seats.tools[index], seats.went[index]) = (mine, went) }
            }
        }
        all(claim) { _ in true }
        let winners = seats.went.indices.filter { seats.went[$0] }
        #expect(winners.count == 1)
        let winner = try #require(winners.first)
        let bytes = try board.bytes

        all(release) { $0 != winner }
        #expect(seats.went.indices.filter { seats.went[$0] } == [winner])
        #expect(try board.bytes == bytes)
    }
}

@Suite struct AClaimThatEndedAndWasMadeAgain {
    /// How the first process's claim ends before a second one claims under the same name.
    enum Ending: CaseIterable, Sendable { case ownRelease, moveToDoneAndBack }

    @Test(arguments: Ending.allCases) func theFirstProcessNeedsForce(_ ending: Ending) throws {
        let board = try GapBoard()
        defer { board.remove() }
        var first = board.process("claude-code"), second = board.process("claude-code")
        try board.call(&first, "claim_item", ["id": "GAP-1"])
        switch ending {
        case .ownRelease:
            try board.call(&first, "release_item", ["id": "GAP-1"])
        case .moveToDoneAndBack:
            try board.call(&second, "update_item", ["id": "GAP-1", "lane": "done"])
            try board.call(&second, "update_item", ["id": "GAP-1", "lane": "todo"])
        }
        try board.call(&second, "claim_item", ["id": "GAP-1"])
        let bytes = try board.bytes
        #expect(board.refused(&first, "release_item", ["id": "GAP-1"]))
        #expect(board.refused(&first, "claim_item", ["id": "GAP-1"]))
        #expect(try board.bytes == bytes)
        #expect(!board.refused(&second, "release_item", ["id": "GAP-1"]))
    }

    @Test func afterAForcedTakeoverOfItsOwnClaimBackTheOtherIsRefused() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var first = board.process("claude-code"), second = board.process("claude-code")
        try board.call(&first, "claim_item", ["id": "GAP-1"])
        try board.call(&second, "claim_item", ["id": "GAP-1", "force": true])
        try board.call(&first, "claim_item", ["id": "GAP-1", "force": true])
        #expect(board.refused(&second, "release_item", ["id": "GAP-1"]))
        #expect(!board.refused(&first, "release_item", ["id": "GAP-1"]))
    }

    @Test func putBackKeepsTheLaterClaimUnderTheSameName() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var first = board.process("claude-code"), second = board.process("claude-code")
        try board.call(&first, "claim_item", ["id": "GAP-1"])
        let firstClaim = try board.item.agentSession
        try board.setInProgress("todo")
        try board.call(&first, "release_item", ["id": "GAP-1"])
        try board.call(&second, "claim_item", ["id": "GAP-1"])
        let secondClaim = try board.item.agentSession
        #expect(secondClaim != firstClaim)

        #expect(try board.item.status == .todo)
        try board.userPutsBack()

        #expect(try board.item.status == .doing)
        #expect(try board.item.agentSession == secondClaim)
        #expect(board.refused(&first, "release_item", ["id": "GAP-1"]))
        #expect(board.refused(&first, "claim_item", ["id": "GAP-1"]))
        #expect(!board.refused(&second, "release_item", ["id": "GAP-1"]))
    }

    @Test func putBackRestoresAClaimThatALaneChangeEnded() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var first = board.process("claude-code"), second = board.process("claude-code")
        try board.call(&first, "claim_item", ["id": "GAP-1"])
        let firstClaim = try board.item.agentSession
        try board.setInProgress("done")
        #expect(try board.item.agent == "")

        try board.userPutsBack()

        #expect(try board.item.agent == "claude-code" && board.item.agentSession == firstClaim)
        // The history of the restored claim is the user's.
        let entry = try #require(board.library.history.last { $0.field == "agent" })
        #expect(entry.new == "claude-code" && entry.actor == "")
        #expect(board.refused(&second, "release_item", ["id": "GAP-1"]))
        #expect(!board.refused(&first, "release_item", ["id": "GAP-1"]))
    }

    /// A board written before claims had ids of their own holds "working" for every claim.
    @Test func aClaimFromBeforeThisVersionNeedsForce() throws {
        let board = try GapBoard()
        defer { board.remove() }
        var agent = board.process("claude-code")
        try board.call(&agent, "claim_item", ["id": "GAP-1"])
        try board.store.edit { library in
            let index = try #require(library.items.firstIndex { $0.number == 1 })
            library.items[index].agentSession = "working"
        }
        var after = board.process("claude-code")
        #expect(board.refused(&after, "release_item", ["id": "GAP-1"]))
        #expect(!board.refused(&after, "release_item", ["id": "GAP-1", "force": true]))
    }
}

@Suite struct NamesThroughTheServer {
    private static let blank = ["", "   ", "\u{200B}\u{200D}", "\u{3164}", "\u{2800}", "\u{301}", "...", "\n\t"]

    @Test(arguments: blank) func aNameThatShowsNothingIsNeverRecordedEmpty(name: String) throws {
        var library = Library()
        _ = try library.addProject(name: "Gap")
        let actor = try library.acting(as: name) { library in
            let id = library.projects[0].id
            _ = try library.add(WorkItem(projectID: id, title: "One"))
            return library.history.last!.actor
        }
        #expect(actor == Library.unnamedAgent)

        var tools = Tools(store: Store(folder: FileManager.default.temporaryDirectory.appending(path: newID())))
        tools.introduce(name)
        #expect(tools.agent == Tools.standIn)
    }

    /// Swift compares strings by meaning, so the code points are compared.
    @Test(arguments: ["Zoe\u{308} Bot", "\u{FF23}laude", "A\u{30A}ke", "\u{212B}gent"])
    func aKeptNameReachesTheFileCodePointForCodePoint(name: String) throws {
        let board = try GapBoard()
        defer { board.remove() }
        var agent = board.process(name)
        try board.call(&agent, "claim_item", ["id": "GAP-1"])
        #expect(try Array(board.item.agent.unicodeScalars) == Array(name.unicodeScalars))
        let entry = try #require(board.library.history.last { $0.field == "agent" })
        #expect(Array(entry.actor.unicodeScalars) == Array(name.unicodeScalars))
    }
}

@Suite(.serialized) struct AHugeNameThroughTheServer {
    @Test(arguments: ["a", "u.", "\u{301}", "\u{FDFA}", "\u{200B}a", "\u{1F468}\u{200D}"])
    func introducingAndClaimingIsQuick(unit: String) throws {
        let board = try GapBoard()
        defer { board.remove() }
        let name = String(repeating: unit, count: 1_000_000 / unit.utf8.count)
        let time = try ContinuousClock().measure {
            var agent = board.process(name)
            try board.call(&agent, "claim_item", ["id": "GAP-1"])
        }
        print("1 MB name of \(unit.unicodeScalars.map(\.value)): \(time)")
        #expect(time < .seconds(20))
        #expect(try !board.item.agent.isEmpty)
    }
}

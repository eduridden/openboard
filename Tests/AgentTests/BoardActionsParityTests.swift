import BoardKit
import Foundation
import Testing
@testable import openboard_mcp

/// A board of its own with project Parity (PAR) with lanes Backlog, Doing, Done and one item to start from.
private struct ParityBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store

    init() throws {
        store = Store(folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try store.edit { library in
            let project = try library.addProject(name: "Parity", key: "PAR")
            let starting = library.lanes.map(\.id)
            _ = try library.addLane(to: project.id, name: "Backlog", status: .todo)
            _ = try library.addLane(to: project.id, name: "Doing", status: .doing)
            _ = try library.addLane(to: project.id, name: "Done", status: .done)
            for id in starting { try library.deleteLane(id) }
        }
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    func tool(_ name: String, _ arguments: JSONValue) throws {
        var tools = Tools(store: store)
        tools.introduce("test-agent")
        _ = try tools.call(try #require(Tools.all.first { $0.name == name }), arguments)
    }

    /// The board without ids, times and the actor: what an item is and what its history says happened.
    var shape: [String] {
        get throws {
            let library = try store.load().library
            return library.items.sorted { $0.number < $1.number }.map { item in
                let lane = library.lane(item.laneID)?.name ?? "?"
                let history = library.history.filter { $0.itemID == item.id }
                    .map { "\($0.field):\($0.old)>\($0.new)" }.sorted()
                return "\(library.reference(item)) \(item.title) | \(item.notes) | \(lane) | \(item.status) | "
                    + "\(item.archivedAt != nil) | \(item.sortOrder) | \(history)"
            }
        }
    }

    func actors() throws -> Set<String> {
        Set(try store.load().library.history.map(\.actor))
    }
}

@Suite struct BoardActionsParity {
    @Test func addGivesTheSameBoardAsCreateItems() throws {
        let tools = try ParityBoard(), actions = try ParityBoard()
        defer { tools.remove(); actions.remove() }
        try tools.tool("create_items", ["project": "PAR", "items": [
            ["title": "Plain"], ["title": "Lane", "lane": "Doing", "notes": "Some notes"], ["title": "By status", "lane": "done"],
        ]])
        try BoardActions.addItem(project: "PAR", title: "Plain", in: actions.store)
        try BoardActions.addItem(project: "PAR", title: "Lane", lane: "Doing", notes: "Some notes", in: actions.store)
        try BoardActions.addItem(project: "PAR", title: "By status", lane: "done", in: actions.store)
        #expect(try tools.shape == actions.shape)
        #expect(try tools.actors() == ["test-agent"])
        #expect(try actions.actors() == [BoardActions.name])
    }

    @Test func moveGivesTheSameBoardAsUpdateItem() throws {
        let tools = try ParityBoard(), actions = try ParityBoard()
        defer { tools.remove(); actions.remove() }
        for board in [tools, actions] {
            try board.tool("create_items", ["project": "PAR", "items": [["title": "One"], ["title": "Two"], ["title": "Three", "lane": "Doing"]]])
        }
        try tools.tool("update_item", ["id": "PAR-1", "lane": "Doing"])
        try tools.tool("update_item", ["id": "PAR-2", "lane": "done"])
        try BoardActions.moveItem("PAR-1", toLane: "Doing", in: actions.store)
        try BoardActions.moveItem("PAR-2", toLane: "done", in: actions.store)
        #expect(try tools.shape == actions.shape)
    }

    @Test func archiveGivesTheSameBoardAsArchiveItem() throws {
        let tools = try ParityBoard(), actions = try ParityBoard()
        defer { tools.remove(); actions.remove() }
        for board in [tools, actions] { try board.tool("create_items", ["project": "PAR", "items": [["title": "One"], ["title": "Two"]]]) }
        try tools.tool("archive_item", ["id": "PAR-1"])
        try BoardActions.archiveItem("PAR-1", in: actions.store)
        #expect(try tools.shape == actions.shape)
    }

    // AC-13: restore_item brings back an item that BoardActions archived, and the restore is in the history.
    @Test func restoreItemBringsBackAnItemArchivedByAnAction() throws {
        let board = try ParityBoard()
        defer { board.remove() }
        try board.tool("create_items", ["project": "PAR", "items": [["title": "One"], ["title": "Two"]]])
        try BoardActions.archiveItem("PAR-1", in: board.store)
        let archived = try board.store.load().library
        let item = try #require(archived.items.first { $0.title == "One" })
        #expect(item.archivedAt != nil)
        let archiving = archived.history.filter { $0.itemID == item.id }
        #expect(archiving.contains { $0.actor == BoardActions.name })

        try board.tool("restore_item", ["id": "PAR-1"])
        let restored = try board.store.load().library
        let back = try #require(restored.items.first { $0.id == item.id })
        #expect(back.archivedAt == nil)
        #expect(restored.items.count == 2)
        let entries = restored.history.filter { $0.itemID == item.id }
        #expect(entries.count > archiving.count, "restoring left no history entry")
        #expect(entries.suffix(entries.count - archiving.count).allSatisfy { $0.actor == "test-agent" })
        #expect(restored.items.first { $0.title == "Two" }?.archivedAt == nil)
    }

    @Test func aClaimedItemKeepsItsClaimThroughActions() throws {
        let board = try ParityBoard()
        defer { board.remove() }
        try board.tool("create_items", ["project": "PAR", "items": [["title": "Mine"]]])
        try board.tool("claim_item", ["id": "PAR-1"])
        let moved = try BoardActions.moveItem("PAR-1", toLane: "Doing", in: board.store)
        #expect(moved.claimedBy == "test-agent")
        #expect(moved.text.contains("claimed by “test-agent”"))
    }

    // AC-15: an action and an agent's tool run at once on one folder, and both items are there.
    @Test func anActionAndCreateItemsAtOnceLoseNothing() throws {
        for _ in 0..<5 {
            let board = try ParityBoard()
            defer { board.remove() }
            let store = board.store
            let failures = Failures()
            DispatchQueue.concurrentPerform(iterations: 2) { which in
                do {
                    if which == 0 {
                        try BoardActions.addItem(project: "PAR", title: "From action", in: store)
                    } else {
                        var tools = Tools(store: store)
                        tools.introduce("test-agent")
                        _ = try tools.call(try #require(Tools.all.first { $0.name == "create_items" }),
                                           ["project": "PAR", "items": [["title": "From tool"]]])
                    }
                } catch { failures.add("\(error)") }
            }
            #expect(failures.all == [])
            let titles = Set(try store.load().library.items.map(\.title))
            #expect(titles == ["From action", "From tool"])
        }
    }
}

private final class Failures: @unchecked Sendable {
    private let lock = NSLock()
    private var found: [String] = []
    func add(_ text: String) { lock.withLock { found.append(text) } }
    var all: [String] { lock.withLock { found } }
}

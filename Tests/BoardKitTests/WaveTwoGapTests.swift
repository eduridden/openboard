import Foundation
import Testing
@testable import BoardKit

private func withStore(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try body(Store(folder: folder))
}

/// What the app's undo does: `AppModel.registerUndo` puts the whole earlier library back, through the same save, and
/// only if the board is still as the edit left it. The app has no test target, so this models it.
private func undo(_ store: Store, from current: Library, to old: Library) throws {
    try store.edit { library in
        guard library == current else { throw BoardError("An agent has changed the board since, so that can't be undone.") }
        library = old
    }
}

/// One agent change of each kind a record can be.
enum AgentChange: String, CaseIterable, CustomTestStringConvertible {
    case project, lanes, label, module
    var testDescription: String { rawValue }

    fileprivate func make(on site: Site, _ library: inout Library) throws {
        switch self {
        case .project:
            var project = site.project
            project.archived = true
            try library.update(project)
        case .lanes:
            // To Do counts as Done and Backlog goes, which moves every item.
            try library.updateLane(site.lane(.todo).id, name: "Shipped", status: .done)
            try library.deleteLane(site.lane(.backlog).id)
        case .label: library.deleteTag(site.tag.id)
        case .module: library.deleteModule(site.module.id)
        }
    }
}

@Suite struct UndoingAPutBack {
    @Test(arguments: AgentChange.allCases)
    func undoRestoresTheBoardAndTheRecordCanGoBackAgain(_ kind: AgentChange) throws {
        try withStore { store in
            let site = try Site()
            try store.edit { $0 = site.library }
            try store.edit { library in try library.acting(as: "claude-code") { try kind.make(on: site, &$0) } }
            let changed = try store.load().library
            let record = try #require(changed.boardHistory.last)
            #expect(changed.boardHistory.count == 1)

            let done = try store.edit { try $0.putBack(record) }
            #expect(done.before == changed && done.after.library != changed)
            // What the app holds after the edit is what a fresh read gives, or its undo would be refused.
            #expect(try store.load().library == done.after.library)

            try undo(store, from: done.after.library, to: changed)
            #expect(try store.load().library == changed)

            // And once more, so a redo has a record to work from.
            try store.edit { try $0.putBack(record) }
        }
    }

    @Test func undoIsRefusedOnceAnAgentHasWritten() throws {
        try withStore { store in
            let site = try Site()
            try store.edit { $0 = site.library }
            try store.edit { library in try library.acting(as: "claude-code") { try AgentChange.label.make(on: site, &$0) } }
            let changed = try store.load().library
            let done = try store.edit { try $0.putBack(changed.boardHistory[0]) }
            try store.edit { library in
                try library.acting(as: "codex") { _ = try $0.addModule(to: site.project.id, name: "Meanwhile") }
            }
            let bytes = try Data(contentsOf: store.file)
            #expect(throws: BoardError.self) { try undo(store, from: done.after.library, to: changed) }
            #expect(try Data(contentsOf: store.file) == bytes)
        }
    }
}

@Suite struct WaveTwoGaps {
    /// AC-34: only items whose values changed, with items that didn't change on the board to tell them from.
    @Test func aRecordLeavesOutItemsTheChangeDidNotAlter() throws {
        var site = try Site()
        let todo = site.lane(.todo).id
        let still = try site.library.add(WorkItem(projectID: site.project.id, laneID: site.lane(.doing).id, title: "still")).id
        let other = try site.library.addProject(name: "Elsewhere")
        let stranger = try site.library.add(WorkItem(projectID: other.id, title: "stranger")).id
        let backlog = site.lane(.backlog).id
        try site.library.acting(as: "claude-code") { try $0.updateLane(backlog, name: "Backlog", status: .todo) }
        guard case let .lanes(_, _, items) = try #require(site.library.boardHistory.last).content else {
            Issue.record("Not a lanes record.")
            return
        }
        #expect(Set(items.map(\.id)) == [site.live, site.putAway, site.plain])
        #expect(!items.map(\.id).contains(still) && !items.map(\.id).contains(stranger))
        #expect(todo != backlog)
    }

    /// AC-3 and AC-22: a live carrier keeps a created label and module, and `removes` names what really goes.
    @Test func aLiveCarrierKeepsACreatedOneAndRemovesNamesWhatGoes() throws {
        var site = try Site()
        try site.library.acting(as: "claude-code") { library in
            try library.addTag(to: site.project.id, name: "New", color: "blue")
            try library.addModule(to: site.project.id, name: "Next")
        }
        let label = site.library.boardHistory[0], module = site.library.boardHistory[1]
        var item = try #require(site.library.item(site.live))
        item.tagIDs = [site.library.tags[1].id]
        item.moduleID = site.library.modules[1].id
        try site.library.update(item)
        for record in [label, module] {
            let before = site.library
            #expect(throws: BoardError.self) { try site.library.putBack(record) }
            #expect(site.library == before)
        }

        (item.tagIDs, item.moduleID) = ([], nil)
        try site.library.update(item)
        let names = Set(site.library.tags.map(\.name) + site.library.modules.map(\.name))
        try site.library.putBack(label)
        try site.library.putBack(module)
        #expect(names.subtracting(site.library.tags.map(\.name) + site.library.modules.map(\.name))
            == Set(label.removes + module.removes))
    }
}

/// The app and each agent's server are separate programs with a `Store` of their own on one file.
@Suite struct CopiesOfTheFileFormat {
    private func format15(_ library: Library) throws -> Data {
        guard case .object(var fields) = try JSONDecoder().decode(JSONValue.self, from: library.data()) else {
            throw BoardError("Not an object")
        }
        (fields["version"], fields["board_history"]) = (15, nil)
        return try JSONEncoder().encode(JSONValue.object(fields))
    }

    private func version(of store: Store) throws -> Int {
        try JSONDecoder().decode(BoardFile.self, from: Data(contentsOf: store.file)).version
    }

    @Test func twoCopiesUpgradeOnceAndLoseNothing() throws {
        try withStore { app in
            let server = Store(folder: app.folder)
            let site = try Site()
            let old = try format15(site.library)
            try old.write(to: app.file)
            // Both read the old file before either writes.
            let seenByApp = try app.load(), seenByServer = try server.load()
            #expect(try Data(contentsOf: app.file) == old)

            try server.edit(known: seenByServer) { library in
                try library.acting(as: "claude-code") {
                    try $0.updateLane(site.lane(.backlog).id, name: "Later", status: .backlog)
                }
            }
            #expect(try version(of: app) == 16)
            // The app's picture of the board is now stale.
            let saved = try app.edit(known: seenByApp) { _ = try $0.addProject(name: "Mine") }
            #expect(saved.after.library.boardHistory.count == 1)
            #expect(saved.after.library.lanes(in: site.project.id)[0].name == "Later")
            #expect(saved.after.library.projects.map(\.name) == ["Site", "Mine"])
            #expect(try Data(contentsOf: app.backups.appending(path: "Before format 16.json")) == old)

            // An older file is put back and upgraded again: the copy stays the first one.
            var other = site.library
            _ = try other.addProject(name: "Later")
            try format15(other).write(to: app.file)
            try app.edit { _ = try $0.addProject(name: "Again") }
            #expect(try version(of: app) == 16)
            #expect(try Data(contentsOf: app.backups.appending(path: "Before format 16.json")) == old)
        }
    }

    @Test func anExportIsFormat14AndCarriesTheRecords() throws {
        try withStore { store in
            var site = try Site()
            try site.rename()
            let data = try store.export(site.library)
            let file = try JSONDecoder().decode(JSONValue.self, from: data)
            #expect(file["version"] == 14)
            guard case .array(let records)? = file["board_history"] else {
                Issue.record("No board_history in the export.")
                return
            }
            #expect(records.count == 1)
        }
    }
}

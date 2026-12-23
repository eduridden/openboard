import Foundation
import Testing
@testable import BoardKit

/// Project "Site" with the four usual lanes, the label Bug and the module Launch, and three items in Backlog: "live"
/// with both, "put away" the same but archived, and "plain" with neither.
struct Site {
    var library = Library()
    let project: Project
    let tag: BoardKit.Tag
    let module: Module
    let live, putAway, plain: String

    init() throws {
        let project = try library.addProject(name: "Site")
        self.project = project
        tag = try library.addTag(to: project.id, name: "Bug", color: "red")
        module = try library.addModule(to: project.id, name: "Launch")
        var ids: [String] = []
        for title in ["live", "put away", "plain"] {
            var item = WorkItem(projectID: project.id, title: title)
            item.notes = "Private words about \(title)"
            if title != "plain" { (item.tagIDs, item.moduleID) = ([tag.id], module.id) }
            ids.append(try library.add(item).id)
        }
        (live, putAway, plain) = (ids[0], ids[1], ids[2])
        library.setArchived([putAway], true)
    }

    func lane(_ status: Status) -> Lane { library.lanes(in: project.id).first { $0.status == status }! }

    /// An agent renames the Backlog lane.
    mutating func rename(as agent: String = "claude-code", to name: String = "Later") throws {
        let lane = lane(.backlog)
        try library.acting(as: agent) { try $0.updateLane(lane.id, name: name, status: lane.status) }
    }
}

private func withStore(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try body(Store(folder: folder))
}

/// The library's file as loose JSON, with `change` made to it.
private func file(of library: Library, _ change: (inout [String: JSONValue]) -> Void) throws -> Data {
    guard case .object(var fields) = try JSONDecoder().decode(JSONValue.self, from: library.data()) else {
        throw BoardError("Not an object")
    }
    change(&fields)
    return try JSONEncoder().encode(JSONValue.object(fields))
}

@Suite struct BoardRecords {
    @Test func aLaneChangeIsOneRecordWithOnlyTheItemsItAltered() throws {
        var site = try Site()
        let before = site.library, backlog = site.lane(.backlog), todo = site.lane(.todo)
        try site.library.acting(as: "claude-code") { try $0.updateLane(backlog.id, name: "Later", status: .todo) }

        let record = try #require(site.library.boardHistory.last)
        #expect(site.library.boardHistory.count == 1)
        #expect(record.projectID == site.project.id && record.actor == "claude-code" && !record.id.isEmpty && record.at > 0)
        guard case let .lanes(old, new, items) = record.content else { Issue.record("Not a lanes record."); return }
        #expect(old.map(\.name) == ["Backlog", "To Do", "In Progress", "Done"])
        #expect(new.map(\.name) == ["Later", "To Do", "In Progress", "Done"])
        #expect(old[0].id == backlog.id && old[0].status == .backlog && new[0].status == .todo)
        #expect(old[1].id == todo.id)
        // Every item in the lane changed status, the archived one too.
        #expect(Set(items.map(\.id)) == [site.live, site.putAway, site.plain])
        let live = try #require(items.first { $0.id == site.live })
        #expect(live.before == BoardChange.ItemState(try #require(before.item(site.live))))
        #expect(live.after == BoardChange.ItemState(try #require(site.library.item(site.live))))

        let text = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
        for word in ["live", "plain", "put away", "Private words", "title", "notes"] {
            #expect(!text.contains(word), "a record holds \(word)")
        }
    }

    @Test func aRenameListsNoItemsAndTheSameAgainAddsNothing() throws {
        var site = try Site()
        try site.rename()
        guard case let .lanes(_, _, items) = try #require(site.library.boardHistory.first).content else {
            Issue.record("Not a lanes record.")
            return
        }
        #expect(items.isEmpty)
        let once = site.library
        try site.rename()
        #expect(site.library == once)
    }

    @Test func onlyTheOrderNumbersChangingIsNoChange() throws {
        var site = try Site()
        site.library.acting(as: "claude-code") { library in
            for index in library.lanes.indices { library.lanes[index].sortOrder += 10 }
        }
        #expect(site.library.boardHistory.isEmpty)
    }

    @Test func aRemovedLabelAndModuleAreRecordedWithTheirItems() throws {
        var site = try Site()
        let tag = site.tag, module = site.module
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id); $0.deleteModule(module.id) }
        #expect(site.library.boardHistory.count == 2)
        for record in site.library.boardHistory {
            switch record.content {
            case let .labels(labels):
                #expect(labels.count == 1 && labels[0].old == tag && labels[0].new == nil)
                #expect(Set(labels[0].itemIDs) == [site.live, site.putAway])
            case let .modules(modules):
                #expect(modules.count == 1 && modules[0].old == module && modules[0].new == nil)
                #expect(Set(modules[0].itemIDs) == [site.live, site.putAway])
            default: Issue.record("Neither a labels nor a modules record.")
            }
        }
    }

    @Test func aCreatedAndAnEditedLabelAndModuleHaveOldAndNewValues() throws {
        var site = try Site()
        let tag = site.tag, module = site.module
        try site.library.acting(as: "claude-code") { library in
            var tag = tag, module = module
            (tag.name, module.description) = ("Defect", "Changed")
            try library.update(tag)
            try library.update(module)
            try library.addTag(to: site.project.id, name: "New", color: "blue")
        }
        var labels: [BoardChange.Revision<BoardKit.Tag>] = [], modules: [BoardChange.Revision<Module>] = []
        for record in site.library.boardHistory {
            if case let .labels(found) = record.content { labels += found }
            if case let .modules(found) = record.content { modules += found }
        }
        #expect(labels.map { $0.old?.name } == ["Bug", nil] && labels.map { $0.new?.name } == ["Defect", "New"])
        #expect(labels.allSatisfy { $0.itemIDs.isEmpty })
        #expect(modules.map { $0.old?.description } == [""] && modules.map { $0.new?.description } == ["Changed"])
    }

    @Test(arguments: ["", "  \n ", "the user", " The User "])
    func anAgentWithNoUsableNameIsRecordedUnderAStandIn(name: String) throws {
        var site = try Site()
        let backlog = site.lane(.backlog)
        let count = site.library.history.count
        try site.library.acting(as: name) { try $0.updateLane(backlog.id, name: "Later", status: .todo) }
        #expect(site.library.boardHistory.map(\.actor) == [Library.unnamedAgent])
        let added = site.library.history.dropFirst(count)
        #expect(!added.isEmpty && added.allSatisfy { $0.actor == Library.unnamedAgent })
        // The same for an entry the change itself writes.
        let id = site.live, more = site.library.history.count
        site.library.acting(as: name) { $0.setArchived([id], true) }
        #expect(site.library.history.dropFirst(more).map(\.actor) == [Library.unnamedAgent])
    }

    @Test func theUsersOwnChangesAreNotRecorded() throws {
        var site = try Site()
        try site.library.updateLane(site.lane(.backlog).id, name: "Later", status: .backlog)
        site.library.deleteTag(site.tag.id)
        try site.library.addProject(name: "Other")
        #expect(site.library.boardHistory.isEmpty)
    }

    @Test func librariesThatDifferOnlyInRecordsAreUnequal() throws {
        var site = try Site()
        try site.rename()
        var other = site.library
        other.boardHistory = []
        #expect(other != site.library)
    }
}

@Suite struct KeepingRecords {
    @Test func noChangeAnAgentMakesAltersTheEarlierRecords() throws {
        var site = try Site()
        try site.rename()
        let kept = site.library.boardHistory
        let changes: [(inout Library) throws -> Void] = [
            { _ in },
            { $0.boardHistory = [] },
            { $0.boardHistory[0].actor = "someone else" },
            { $0.boardHistory.append($0.boardHistory[0]) },
            { $0 = Library() },
            { $0.deleteProject(site.project.id) },
            { $0.delete(items: [site.live]); $0.boardHistory = [] },
        ]
        for change in changes {
            var library = site.library
            try library.acting(as: "claude-code", change)
            #expect(Array(library.boardHistory.prefix(kept.count)) == kept)
            #expect(try Library(data: library.data()) == library)
            for added in library.boardHistory.dropFirst(kept.count) {
                // Only the archive that stands in for a deleted project.
                guard case .project(_, false, true) = added.content else { Issue.record("Not computed: \(added)"); continue }
            }
        }
    }

    @Test func theUsersDeleteOfAProjectRemovesItsRecords() throws {
        var site = try Site()
        try site.rename()
        _ = try site.library.acting(as: "claude-code") { try $0.addProject(name: "Other") }
        site.library.deleteProject(site.project.id)
        #expect(site.library.boardHistory.map(\.projectID) != [] && site.library.boardHistory.allSatisfy { $0.projectID != site.project.id })
    }

    @Test func recordsSurviveASaveAnExportAndTwoImports() throws {
        var site = try Site()
        let tag = site.tag
        try site.rename()
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id) }
        let records = site.library.boardHistory
        #expect(records.count == 2)
        #expect(try Library(data: site.library.data()) == site.library)

        try withStore { store in
            let export = try store.export(site.library, only: site.project.id)
            let read = try store.read(export: export)
            var other = Library()
            other.merge(read)
            #expect(other.boardHistory == records)
            other.merge(read)
            #expect(other.boardHistory == records)

            // An export with no records takes none away.
            var bare = read
            bare.boardHistory = []
            other.merge(bare)
            #expect(other.boardHistory == records)
        }
    }

    @Test func anExportOfOneProjectHoldsNoOtherRecords() throws {
        var site = try Site()
        try site.rename()
        let other = try site.library.acting(as: "claude-code") { try $0.addProject(name: "Secret plans") }
        let data = try site.library.data(only: site.project.id)
        #expect(try Library(data: data).boardHistory == site.library.boardHistory.filter { $0.projectID == site.project.id })
        #expect(!String(decoding: data, as: UTF8.self).contains(other.id))
    }

    @Test func anImportAddsNoRecordsToAProjectAlreadyOnTheBoard() throws {
        var site = try Site()
        try site.rename()
        var incoming = site.library
        try incoming.acting(as: "mallory") { try $0.updateLane(site.lane(.todo).id, name: "Planted", status: .todo) }
        var mine = site.library
        mine.boardHistory = []
        mine.merge(incoming)
        #expect(mine.boardHistory.isEmpty)
    }

    @Test func aRecordIsTakenOncePerID() throws {
        var site = try Site()
        try site.rename()
        let record = site.library.boardHistory[0]
        var twice = record
        twice.actor = "a second one"
        var other = record
        other.actor = "a third one"

        // The record already here stays, whatever arrives with its id, even for a new project.
        var mine = site.library
        var incoming = Library()
        let project = try incoming.addProject(name: "New")
        other.projectID = project.id
        incoming.boardHistory = [other]
        mine.merge(incoming)
        #expect(mine.boardHistory == [record])

        // Two with one id inside a file.
        var doubled = site.library
        doubled.boardHistory = [record, twice]
        var empty = Library()
        empty.merge(doubled)
        #expect(empty.boardHistory == [record])
        #expect(try Library(data: doubled.data()).boardHistory == [record])
    }

    @Test func recordsOfProjectsAFileDoesNotHoldAreDropped() throws {
        var site = try Site()
        try site.rename()
        var stray = site.library.boardHistory[0]
        (stray.id, stray.projectID) = (newID(), "not-there")
        var incoming = site.library
        incoming.boardHistory.append(stray)
        var empty = Library()
        empty.merge(incoming)
        #expect(empty.boardHistory == site.library.boardHistory)
        #expect(try Library(data: incoming.data()).boardHistory == site.library.boardHistory)
    }
}

/// One of each kind of record, with every optional list filled.
private func everyKind() throws -> Library {
    var site = try Site()
    let tag = site.tag, module = site.module, backlog = site.lane(.backlog)
    try site.library.acting(as: "claude-code") { library in
        try library.updateLane(backlog.id, name: "Later", status: .todo)
        library.deleteTag(tag.id)
        library.deleteModule(module.id)
        try library.addProject(name: "Other")
    }
    return site.library
}

private extension JSONValue {
    var fields: [String: JSONValue] { if case .object(let fields) = self { fields } else { [:] } }
    var values: [JSONValue] { if case .array(let values) = self { values } else { [] } }
}

/// Every way to spoil one record of `everyKind`: the path to remove or replace.
private let spoils: [(kind: String, path: [String], value: JSONValue?)] = {
    var spoils: [(String, [String], JSONValue?)] = []
    func gone(_ kind: String, _ path: String...) { spoils.append((kind, path, nil)) }
    func set(_ kind: String, _ value: JSONValue, _ path: String...) { spoils.append((kind, path, value)) }
    for kind in ["lanes", "labels", "modules", "project"] {
        for field in ["id", "project_id", "at", "actor", "kind"] { gone(kind, field) }
    }
    set("lanes", "everything", "kind")
    for list in ["old_lanes", "new_lanes", "items"] { gone("lanes", list) }
    for field in ["id", "name", "status"] { gone("lanes", "old_lanes", "0", field) }
    set("lanes", "someday", "new_lanes", "0", "status")
    for field in ["id", "before", "after"] { gone("lanes", "items", "0", field) }
    for field in ["lane_id", "sort_order", "status", "agent", "agent_session"] { gone("lanes", "items", "0", "after", field) }
    set("lanes", "someday", "items", "0", "before", "status")
    for kind in ["labels", "modules"] {
        gone(kind, kind)
        gone(kind, kind, "0", "items")
        gone(kind, kind, "0", "old")
        for field in ["id", "project_id", "name"] { gone(kind, kind, "0", "old", field) }
    }
    for field in ["name", "archived"] { gone("project", field) }
    return spoils
}()

private func spoil(_ value: JSONValue, _ path: ArraySlice<String>, _ new: JSONValue?) -> JSONValue {
    let step = path.first!
    if case .array(var list) = value {
        let index = Int(step)!
        list[index] = spoil(list[index], path.dropFirst(), new)
        return .array(list)
    }
    var fields = value.fields
    precondition(fields[step] != nil, "no \(step) to spoil")
    fields[step] = path.count == 1 ? new : spoil(fields[step]!, path.dropFirst(), new)
    return .object(fields)
}

@Suite struct RecordFiles {
    @Test func everyKindRoundTrips() throws {
        let library = try everyKind()
        #expect(library.boardHistory.count == 4)
        #expect(try Library(data: library.data()) == library)
    }

    @Test(arguments: spoils.indices)
    func aSpoiledRecordRefusesTheWholeFile(_ number: Int) throws {
        let (kind, path, value) = spoils[number]
        let data = try file(of: everyKind()) { fields in
            var records = fields["board_history"]!.values
            let index = records.firstIndex { $0["kind"]?.text == kind }!
            records[index] = spoil(records[index], path[...], value)
            fields["board_history"] = .array(records)
        }
        try withStore { store in
            try data.write(to: store.file)
            #expect(throws: (any Error).self, "\(kind) \(path)") { try store.load() }
            #expect(throws: (any Error).self) { try store.edit { try $0.addProject(name: "New") } }
            #expect(try Data(contentsOf: store.file) == data)
        }
    }

    @Test func aStoredNameIsNeverEmptyOrTheUser() throws {
        for name in ["", "THE USER"] {
            let data = try file(of: everyKind()) { fields in
                var records = fields["board_history"]!.values
                records[0] = spoil(records[0], ["actor"], .string(name))
                fields["board_history"] = .array(records)
            }
            #expect(try Library(data: data).boardHistory[0].actor == Library.unnamedAgent)
        }
    }

    @Test(arguments: [Int64.min, .max])
    func extremeDatesLoad(_ date: Int64) throws {
        var library = try everyKind()
        for index in library.boardHistory.indices {
            library.boardHistory[index].at = date
            if case .lanes(let old, let new, var items) = library.boardHistory[index].content {
                items[0].before.completedAt = date
                items[0].after.sortOrder = date < 0 ? .min : .max
                library.boardHistory[index].content = .lanes(old: old, new: new, items: items)
            }
        }
        let loaded = try Library(data: library.data())
        // Loading brings a time out of range to the nearer end of it.
        let bound: Int64 = date < 0 ? 0 : 253_402_000_000_000
        var expected = library
        for index in expected.boardHistory.indices {
            expected.boardHistory[index].at = bound
            if case .lanes(let old, let new, var items) = expected.boardHistory[index].content {
                items[0].before.completedAt = bound
                expected.boardHistory[index].content = .lanes(old: old, new: new, items: items)
            }
        }
        #expect(loaded == expected)
        _ = try loaded.data()
    }

    @Test func aFormat15FileIsUpgradedOnItsFirstSaveAndKept() throws {
        try withStore { store in
            let site = try Site()
            let old = try file(of: site.library) { fields in
                fields["version"] = 15
                fields["board_history"] = nil
            }
            try old.write(to: store.file)
            #expect(try store.load().library == site.library)
            let copy = store.backups.appending(path: "Before format 16.json")
            #expect(!FileManager.default.fileExists(atPath: copy.path))
            try store.edit { _ = try $0.addProject(name: "New") }
            #expect(try Data(contentsOf: copy) == old)
            #expect(try JSONDecoder().decode(BoardFile.self, from: Data(contentsOf: store.file)).version == 16)
        }
    }

    @Test func aFormat17FileIsRefusedAndLeftAlone() throws {
        try withStore { store in
            let data = Data(#"{"format":"openboard","version":17,"projects":[],"tasks":[]}"#.utf8)
            try data.write(to: store.file)
            #expect(throws: BoardError("This file is from a newer OpenBoard (format 17).", kind: .newerFormat)) { try store.load() }
            #expect(throws: BoardError.self) { try store.edit { try $0.addProject(name: "New") } }
            #expect(try Data(contentsOf: store.file) == data)
        }
    }
}

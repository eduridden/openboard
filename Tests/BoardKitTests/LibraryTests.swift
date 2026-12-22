import Foundation
import Testing
@testable import BoardKit

private func sample() throws -> Data {
    try Data(contentsOf: #require(Bundle.module.url(forResource: "sample-data", withExtension: "json", subdirectory: "Fixtures")))
}

private struct Board {
    var library = Library()
    let project: Project
    var lanes: [Lane] { library.lanes(in: project.id) }

    init(_ titles: String...) throws {
        project = try library.addProject(name: "Personal Website")
        for title in titles { try library.add(WorkItem(projectID: project.id, title: title)) }
    }

    func titles(_ lane: Int) -> [String] { library.items(inLane: lanes[lane].id).map(\.title) }
    func id(_ title: String) -> String { library.items.first { $0.title == title }!.id }
}

@Suite struct Items {
    @Test func newItemsGetNumbersThatAreNeverReused() throws {
        var board = try Board("a", "b")
        #expect(board.library.items.map { board.library.reference($0) } == ["PW-1", "PW-2"])
        board.library.delete(items: [board.id("b")])
        // The memory of deleted numbers has to survive a save.
        board.library = try Library(data: board.library.data())
        let c = try board.library.add(WorkItem(projectID: board.project.id, title: "c"))
        #expect(c.number == 3)
    }

    @Test func movingWithinAndBetweenLanes() throws {
        var board = try Board("a", "b", "c")
        board.library.move([board.id("c")], toLane: board.lanes[0].id, before: board.id("a"))
        #expect(board.titles(0) == ["c", "a", "b"])
        board.library.move([board.id("a")], toLane: board.lanes[2].id, before: nil)
        board.library.move([board.id("b")], toLane: board.lanes[2].id, before: board.id("a"))
        #expect(board.titles(0) == ["c"])
        #expect(board.titles(2) == ["b", "a"])
        #expect(board.library.item(board.id("a"))?.status == .doing)
        #expect(board.library.history(of: board.id("a")).first?.new == "In Progress")
    }

    @Test func droppingAnItemBeforeItselfKeepsTheOrder() throws {
        var board = try Board("a", "b", "c")
        board.library.move([board.id("b")], toLane: board.lanes[0].id, before: board.id("b"))
        #expect(board.titles(0) == ["a", "b", "c"])
    }

    @Test func completionTimeFollowsDone() throws {
        var board = try Board("a")
        board.library.complete(board.id("a"))
        #expect(board.library.items[0].status == .done)
        #expect(board.library.items[0].completedAt != nil)
        board.library.shift(board.id("a"), by: -1)
        #expect(board.library.items[0].completedAt == nil)
        board.library.shift(board.id("a"), by: 5)
        #expect(board.titles(2) == ["a"])
    }

    @Test func updateRecordsEachFieldAndMergesTyping() throws {
        var board = try Board("a")
        var item = board.library.items[0]
        item.priority = .high
        item.due = Day("2026-12-24")
        try board.library.update(item)
        #expect(Set(board.library.history(of: item.id).map(\.field)) == ["created", "priority", "due date"])
        for title in ["ab", "abc"] { item.title = title; try board.library.update(item) }
        let titles = board.library.history(of: item.id).filter { $0.field == "title" }
        #expect(titles.map(\.old) == ["a"] && titles.map(\.new) == ["abc"])
        item.title = "  "
        #expect(throws: BoardError.self) { try board.library.update(item) }
    }

    @Test func changingTheLaneInAnEditMovesTheItem() throws {
        var board = try Board("a")
        var item = board.library.items[0]
        item.laneID = board.lanes[3].id
        try board.library.update(item)
        #expect(board.library.items[0].status == .done)
        #expect(board.library.items[0].completedAt != nil)
    }

    @Test func archiveHidesAndRestores() throws {
        var board = try Board("a", "b")
        board.library.setArchived([board.id("a")], true)
        #expect(board.titles(0) == ["b"])
        #expect(board.library.search("a").isEmpty)
        #expect(board.library.archivedItems(in: board.project.id).count == 1)
        board.library.setArchived([board.id("a")], false)
        #expect(board.titles(0) == ["b", "a"])
    }

    @Test func searchMatchesWordsInAnyOrderAcrossFields() throws {
        var board = try Board("Fix café menu", "Other")
        let tag = try board.library.addTag(to: board.project.id, name: "Design", color: "red")
        var item = board.library.items[0]
        item.tagIDs = [tag.id]
        try board.library.update(item)
        #expect(board.library.search("design CAFE").map(\.title) == ["Fix café menu"])
        #expect(board.library.search("pw-2").map(\.title) == ["Other"])
        #expect(board.library.search("  ").isEmpty)
    }
}

@Suite struct Structure {
    @Test func keysAreSuggestedAndUnique() throws {
        var library = Library()
        #expect(try library.addProject(name: "Website").key == "WEB")
        #expect(try library.addProject(name: "Website").key == "WEB2")
        #expect(try library.addProject(name: "日本語").key == "PRJ")
        #expect(throws: BoardError.self) { try library.addProject(name: "X", key: "web") }
        #expect(throws: BoardError.self) { try library.addProject(name: "X", key: "1AB") }
    }

    @Test func deletingALaneKeepsItsItems() throws {
        var board = try Board("a", "b")
        board.library.setArchived([board.id("b")], true)
        try board.library.deleteLane(board.lanes[0].id)
        #expect(board.titles(0) == ["a"])
        #expect(board.library.item(board.id("a"))?.status == .todo)
        #expect(board.library.item(board.id("b"))?.laneID == board.lanes[0].id)
        for _ in 0..<2 { try board.library.deleteLane(board.lanes[0].id) }
        #expect(throws: BoardError.self) { try board.library.deleteLane(board.lanes[0].id) }
        #expect(board.library.items(in: board.project.id).count == 1)
    }

    @Test func newLanesGoBeforeDone() throws {
        var board = try Board()
        try board.library.addLane(to: board.project.id, name: "Review")
        #expect(board.lanes.map(\.name) == ["Backlog", "To Do", "In Progress", "Review", "Done"])
    }

    @Test func retypingALaneRetypesItsItems() throws {
        var board = try Board("a")
        try board.library.updateLane(board.lanes[0].id, name: "Shipped", status: .done)
        #expect(board.library.items[0].completedAt != nil)
    }

    @Test func deletingAProjectLeavesNothingBehind() throws {
        var library = try Library(data: sample())
        for project in library.projects { library.deleteProject(project.id) }
        #expect(library == Library())
    }

    @Test func whatAnAgentDeletesIsArchived() throws {
        var board = try Board("a", "b")
        let a = board.id("a"), b = board.id("b"), key = board.library.projects[0].key
        try board.library.addTag(to: board.project.id, name: "Bug", color: "red")
        board.library.togglePin(b)
        let before = board.library

        // One item, along with other changes, which are kept.
        board.library.acting(as: "claude-code") { $0.delete(items: [a]) }
        #expect(board.library.items.count == 2 && board.titles(0) == ["b"])
        #expect(board.library.item(a)?.archivedAt != nil && board.library.item(a)?.number == before.item(a)?.number)
        #expect(board.library.history(of: a).map(\.field) == ["archived", "created"])
        #expect(board.library.history(of: a).first?.actor == "claude-code")
        board.library.setArchived([a], false)
        #expect(Set(board.titles(0)) == ["a", "b"])

        // A project, even when another takes its key, and even when everything goes.
        let attempts: [(inout Library) throws -> Void] = [
            { $0.deleteProject(board.project.id) },
            { $0.deleteProject(board.project.id); try $0.addProject(name: "Other", key: key) },
            { $0 = Library() },
        ]
        for attempt in attempts {
            var library = before
            try library.acting(as: "claude-code", attempt)
            var project = try #require(library.project(board.project.id))
            #expect(project.archived && project.key == key)
            project.archived = false
            try library.update(project)
            #expect(library.items(in: project.id) == before.items(in: project.id))
            #expect(library.lanes(in: project.id) == before.lanes(in: project.id) && library.tags == before.tags)
            #expect(library.isPinned(b) && library.history(of: a) == before.history(of: a))
            #expect(try Library(data: library.data()) == library)
        }

        // The person using the app can still delete.
        board.library.delete(items: [a])
        #expect(board.library.items.map(\.title) == ["b"])
    }

    @Test func labelsAndModulesDetachWhenDeleted() throws {
        var board = try Board("a")
        let tag = try board.library.addTag(to: board.project.id, name: "Bug", color: "red")
        #expect(throws: BoardError.self) { try board.library.addTag(to: board.project.id, name: "bug", color: "red") }
        let module = try board.library.addModule(to: board.project.id, name: "Launch")
        var item = board.library.items[0]
        (item.tagIDs, item.moduleID) = ([tag.id], module.id)
        try board.library.update(item)
        board.library.deleteTag(tag.id)
        board.library.deleteModule(module.id)
        #expect(board.library.items[0].tagIDs.isEmpty && board.library.items[0].moduleID == nil)
    }
}

@Suite struct Files {
    @Test func openBoardSampleRoundTrips() throws {
        let library = try Library(data: sample())
        #expect(library.projects.count == 5)
        #expect(!library.items.isEmpty && !library.cycles.isEmpty && !library.pins.isEmpty)
        #expect(try Library(data: library.data()) == library)
    }

    @Test func oneProjectExportsAloneAndMergesBack() throws {
        let library = try Library(data: sample())
        let project = library.activeProjects[0]
        var other = Library()
        try other.addProject(name: "Mine")
        other.merge(try Library(data: library.data(only: project.id)))
        #expect(other.activeProjects.map(\.name) == ["Mine", project.name])
        #expect(other.items(in: project.id).map(\.id) == library.items(in: project.id).map(\.id))
        let once = other
        other.merge(try Library(data: library.data(only: project.id)))
        #expect(other.items.count == once.items.count && other.activeProjects == once.activeProjects)
    }

    @Test func oldFilesWithoutLanesAreRepaired() throws {
        let json = """
        {"format":"openboard","version":1,"projects":[{"id":"p","name":"Old","created_at":1,"sort_order":0}],
         "tasks":[{"id":"t","project_id":"p","title":"x","status":"doing","priority":"normal","created_at":1},
                  {"id":"u","project_id":"p","title":"y","status":"done","priority":"high","created_at":1,"module_id":"gone"}]}
        """
        let library = try Library(data: Data(json.utf8))
        #expect(library.items.map { library.reference($0) } == ["OLD-1", "OLD-2"])
        #expect(library.items.map { library.lane($0.laneID)?.name } == ["In Progress", "Done"])
        #expect(library.items[0].priority == .none && library.items[1].moduleID == nil)
    }

    @Test func hugeNumbersInAFileDoNoHarm() throws {
        var board = try Board("a", "b")
        board.library.projects[0].sortOrder = .max
        board.library.lanes[0].sortOrder = .max
        board.library.items[0].number = .max
        board.library.items[1].sortOrder = .min
        board.library.retiredNumbers = [board.project.id: .max]
        var library = try Library(data: board.library.data())
        library.merge(try Library(data: board.library.data()))
        _ = try library.addProject(name: "Another")
        _ = try library.addLane(to: board.project.id, name: "Review", status: .doing)
        let item = try library.add(WorkItem(projectID: board.project.id, title: "c"))
        #expect(item.number == 4)
        #expect(Set(library.items.map(\.number)) == [2, 3, 4])
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: BoardError.self) { try Library(data: Data(#"{"format":"x","projects":[],"tasks":[]}"#.utf8)) }
        #expect(throws: BoardError.self) { try Library(data: Data(#"{"format":"openboard","version":99}"#.utf8)) }
    }

    @Test func storeSavesLoadsAndBacksUpOncePerDay() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: newID())
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        #expect(try store.load().library == Library())
        let first = try store.edit { try $0.addProject(name: "One") }.after.library
        try store.edit { try $0.addProject(name: "Two") }
        let last = try store.edit { try $0.addProject(name: "Three") }.after
        #expect(try store.load().library == last.library && last.library.projects.count == 3)
        let copies = try FileManager.default.contentsOfDirectory(at: store.backups, includingPropertiesForKeys: nil)
        #expect(copies.count == 1)
        #expect(try Library(data: Data(contentsOf: copies[0])) == first)
        try Data("nonsense".utf8).write(to: store.file)
        #expect(throws: (any Error).self) { try store.load() }
        #expect(throws: (any Error).self) { try store.edit { try $0.addProject(name: "Four") } }
        #expect(try String(contentsOf: store.file, encoding: .utf8) == "nonsense")
    }

    /// The app and agents save the same file, each with its own older copy in memory.
    @Test func editsFromSeveralWritersAllSurvive() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: newID())
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        let start = try store.edit { try $0.addProject(name: "Shared").id }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for writer in 0..<8 {
                group.addTask {
                    var known = start.after
                    for turn in 0..<10 {
                        known = try store.edit(known: known) {
                            try $0.add(WorkItem(projectID: start.value, title: "\(writer).\(turn)"))
                        }.after
                    }
                }
            }
            try await group.waitForAll()
        }
        let items = try store.load().library.items
        #expect(Set(items.map(\.title)).count == 80 && Set(items.map(\.number)) == Set(1...80))
    }

    @Test func anEditSaysWhatItWasMadeTo() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: newID())
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder)
        let mine = try store.edit { try $0.addProject(name: "One") }.after
        let theirs = try store.edit { try $0.addProject(name: "Two") }.after
        let next = try store.edit(known: mine) { try $0.addProject(name: "Three") }
        #expect(next.before == theirs.library && next.after.library.projects.count == 3)
        #expect(throws: BoardError.self) { try store.edit { _ = try $0.addProject(name: "Four"); throw BoardError("no") } }
        #expect(try store.load().library == next.after.library)
    }

    @Test func typingAndSavesFromElsewhereAreMerged() {
        #expect(mergeText(typed: "a", base: "a", saved: "b") == "b")
        #expect(mergeText(typed: "a b", base: "a", saved: "a") == "a b")
        #expect(mergeText(typed: "a b", base: "a", saved: "a b") == "a b")
        #expect(mergeText(typed: "a b", base: "a", saved: "a\n\nagent") == "a b\n\nagent")
        #expect(mergeText(typed: "typed", base: "", saved: "agent") == "typed\n\nagent")
        #expect(mergeText(typed: "a b", base: "a", saved: "z") == "a b")
    }

    @Test func daysAreRealDates() {
        #expect(Day("2026-02-30") == nil && Day("2026-2-3") == nil && Day("abcd-ef-gh") == nil)
        #expect(Day("2028-02-28")?.adding(days: 1) == Day("2028-02-29"))
        #expect(Day("2026-10-04").map { Day($0.date) } == Day("2026-10-04"))
    }
}

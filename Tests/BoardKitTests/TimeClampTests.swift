import Foundation
import Testing
@testable import BoardKit

/// The last moment the board keeps, in the year 9999.
private let last: Int64 = 253_402_000_000_000

/// A board where every time there is holds `time`: a project, an item, its history, a link, an image and a record.
private func board(at time: Int64) throws -> (Library, item: String) {
    var library = Library()
    let project = try library.addProject(name: "Site")
    let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
    var link = try WebLink("example.com")
    link.createdAt = time
    try library.add(link, to: id)
    try library.add(Picture(id: newID(), name: "shot", format: .png, createdAt: time), to: id)

    library.projects[0].createdAt = time
    library.items[0].createdAt = time
    library.items[0].completedAt = time
    library.items[0].archivedAt = time
    // The last entry is the user's own title change, which the next one is folded into.
    library.history.append(Change(itemID: id, field: "title", old: "Zero", new: "One"))
    for index in library.history.indices { library.history[index].at = time }

    var state = BoardChange.ItemState(library.items[0])
    state.completedAt = time
    let lanes = library.lanes.map(BoardChange.LaneValue.init)
    var record = BoardChange(projectID: project.id, actor: "claude-code", content: .lanes(
        old: lanes, new: lanes, items: [BoardChange.ItemChange(id: id, before: state, after: state)]))
    record.at = time
    library.boardHistory = [record]
    return (library, id)
}

/// Every time in the library, the ones inside records too.
private func times(in library: Library) -> [Int64?] {
    var times: [Int64?] = library.projects.map(\.createdAt)
    for item in library.items {
        times += [item.createdAt, item.completedAt, item.archivedAt]
        times += item.links.map(\.createdAt) + item.images.map(\.createdAt)
    }
    times += library.history.map(\.at)
    for record in library.boardHistory {
        times.append(record.at)
        if case let .lanes(_, _, items) = record.content { times += items.flatMap { [$0.before.completedAt, $0.after.completedAt] } }
    }
    return times
}

private let extremes: [(Int64, Int64)] = [(.min, 0), (-1, 0), (.max, last), (last + 1, last), (0, 0), (last, last)]

@Suite struct TimesFromAFile {
    @Test(arguments: extremes) func loadingBringsEveryTimeIntoRange(time: Int64, kept: Int64) throws {
        let (start, _) = try board(at: time)
        let loaded = try Library(data: start.data())
        let found = times(in: loaded)
        // The project's one, the item's three, a link's, an image's and a record's three, and one per history entry.
        #expect(found.count == 9 + loaded.history.count)
        #expect(found.allSatisfy { $0 == kept }, "\(found)")
    }

    @Test(arguments: extremes) func mergingBringsEveryTimeIntoRange(time: Int64, kept: Int64) throws {
        let (incoming, _) = try board(at: time)
        var library = Library()
        library.merge(incoming)
        let found = times(in: library)
        #expect(found.count == 9 + library.history.count)
        #expect(found.allSatisfy { $0 == kept }, "\(found)")
    }

    @Test(arguments: [Int64.min, .max]) func aTitleAndNotesEditWorksAfterwards(time: Int64) throws {
        let (start, id) = try board(at: time)
        var library = try Library(data: start.data())
        var item = try #require(library.item(id))
        item.title = "Two"
        try library.update(item)
        item = try #require(library.item(id))
        item.notes = "Notes"
        try library.update(item)
        #expect(library.item(id)?.title == "Two" && library.item(id)?.notes == "Notes")
    }

    @Test(arguments: [(Int64.min, Int64(0)), (Int64.max, last)])
    func putBackWorksOnARecordWithAnExtremeCompletionTime(time: Int64, kept: Int64) throws {
        var library = Library()
        let project = try library.addProject(name: "Site")
        let shipped = try library.addLane(to: project.id, name: "Shipped", status: .done)
        let id = try library.add(WorkItem(projectID: project.id, laneID: shipped.id, title: "One")).id
        // Removing one of two Done lanes moves the item and keeps its completion time.
        try library.acting(as: "claude-code") { try $0.deleteLane(shipped.id) }

        library.items[0].completedAt = time
        guard case .lanes(let old, let new, var changes) = library.boardHistory[0].content else {
            Issue.record("Not a lanes record.")
            return
        }
        changes[0].before.completedAt = time
        changes[0].after.completedAt = time
        library.boardHistory[0].content = .lanes(old: old, new: new, items: changes)

        var loaded = try Library(data: library.data())
        #expect(loaded.item(id)?.completedAt == kept)
        let start = now()
        try loaded.putBack(loaded.boardHistory[0])

        // Back in its old lane, so it was still seen as the change left it. A time to come becomes now.
        let item = try #require(loaded.item(id))
        #expect(item.laneID == shipped.id && item.status == .done)
        let completed = try #require(item.completedAt)
        if kept == 0 { #expect(completed == 0) } else { #expect((start...now()).contains(completed)) }
    }

    @Test func aTimeThatIsNotThereStaysThatWay() throws {
        var library = Library()
        let project = try library.addProject(name: "Site")
        _ = try library.add(WorkItem(projectID: project.id, title: "One"))
        let loaded = try Library(data: library.data())
        #expect(loaded.items[0].completedAt == nil && loaded.items[0].archivedAt == nil)
        #expect(loaded == library)
    }
}

import Foundation
import Testing
@testable import BoardKit

private typealias Lanes = BoardChange.LaneValue
private typealias States = [String: BoardChange.ItemState]

private extension Library {
    func meaning(of projectID: String) -> [Lanes] { lanes(in: projectID).map(Lanes.init) }

    var states: States { Dictionary(uniqueKeysWithValues: items.map { ($0.id, BoardChange.ItemState($0)) }) }

    var newest: BoardChange { boardHistory.last! }

    /// The refusal, after checking that nothing changed.
    @discardableResult
    mutating func refusal(_ record: BoardChange, sourceLocation: SourceLocation = #_sourceLocation) -> String {
        let before = self
        var message = ""
        do {
            try putBack(record)
            Issue.record("Put back.", sourceLocation: sourceLocation)
        } catch {
            message = error.localizedDescription
        }
        #expect(self == before, sourceLocation: sourceLocation)
        return message
    }
}

/// `Site` with an item in To Do, another there but archived, one Done and one claimed, then an agent's change that
/// renames Backlog and makes it Done, makes Done count as To Do, puts In Progress first and makes it Done, which ends
/// the claim, and removes To Do.
private struct Reshaped {
    var site = try! Site()
    let before: Library
    let waiting, shelved, finished, claimed: String
    var library: Library { get { site.library } set { site.library = newValue } }

    init() throws {
        var ids: [String] = []
        for (title, status) in [("waiting", Status.todo), ("shelved", .todo), ("finished", .done), ("claimed", .doing)] {
            let item = WorkItem(projectID: site.project.id, laneID: site.lane(status).id, title: title)
            ids.append(try site.library.add(item).id)
        }
        (waiting, shelved, finished, claimed) = (ids[0], ids[1], ids[2], ids[3])
        site.library.setArchived([shelved], true)
        try site.library.claim(claimed, by: "codex")
        before = site.library
        let backlog = site.lane(.backlog).id, todo = site.lane(.todo).id
        let doing = site.lane(.doing).id, done = site.lane(.done).id
        try site.library.acting(as: "claude-code") { library in
            try library.updateLane(backlog, name: "Shipped", status: .done)
            try library.updateLane(done, name: "Done", status: .todo)
            library.moveLane(doing, before: backlog)
            try library.updateLane(doing, name: "In Progress", status: .done)
            try library.deleteLane(todo)
        }
    }

    func lane(_ name: String) -> Lane { site.library.lanes(in: site.project.id).first { $0.name == name }! }
}

@Suite struct PuttingBackLanes {
    @Test func onePutBackRestoresTheLanesAndTheItems() throws {
        var board = try Reshaped()
        let id = board.site.project.id
        #expect(board.library.meaning(of: id) != board.before.meaning(of: id))
        try board.library.putBack(board.library.newest)
        #expect(board.library.meaning(of: id) == board.before.meaning(of: id))
        #expect(board.library.states == board.before.states)
        #expect(board.library.item(board.shelved)?.archivedAt == board.before.item(board.shelved)?.archivedAt)
        #expect(try Library(data: board.library.data()) == board.library)
    }

    @Test func everyItemItAltersHasAUsersEntryAndTheRecordStays() throws {
        var board = try Reshaped()
        let records = board.library.boardHistory, count = board.library.history.count
        let then = board.library
        try board.library.putBack(board.library.newest)
        #expect(board.library.boardHistory == records)
        let added = board.library.history.dropFirst(count)
        #expect(added.allSatisfy { $0.actor.isEmpty })
        for item in board.library.items {
            let was = then.item(item.id)!
            let entries = added.filter { $0.itemID == item.id }
            let moved = was.laneID != item.laneID || was.status != item.status
            #expect(entries.filter { $0.field == "status" }.count == (moved ? 1 : 0), "\(item.title)")
            #expect(entries.filter { $0.field == "agent" }.count == (was.agent != item.agent ? 1 : 0), "\(item.title)")
        }
        let claimed = added.filter { $0.itemID == board.claimed }.map { [$0.field, $0.old, $0.new] }
        #expect(claimed.contains(["agent", "", "codex"]))
        let waiting = added.filter { $0.itemID == board.waiting }.map { [$0.field, $0.old, $0.new] }
        #expect(waiting == [["status", "Shipped", "To Do"]])
        // A second time changes nothing.
        let record = board.library.newest
        board.library.refusal(record)
    }

    @Test func itIsRefusedOnceTheLanesHaveChangedAgain() throws {
        var board = try Reshaped()
        let record = board.library.newest
        try board.library.updateLane(board.lane("Done").id, name: "Elsewhere", status: .todo)
        #expect(board.library.refusal(record).contains("lanes"))
    }

    @Test func anItemMovedSinceStaysWhereItIs() throws {
        var board = try Reshaped()
        let done = board.lane("Done").id
        board.library.move([board.waiting], toLane: done, before: nil)
        try board.library.putBack(board.library.newest)
        // It stays in that lane, and follows what the lane counts as again.
        #expect(board.library.item(board.waiting)?.laneID == done)
        #expect(board.library.item(board.waiting)?.status == .done)
        #expect(board.library.item(board.waiting)?.completedAt != nil)
        #expect(board.library.item(board.shelved)?.laneID == board.before.item(board.shelved)?.laneID)
    }

    @Test func otherItemsBeingRenumberedDoesNotStrandOne() throws {
        var board = try Reshaped()
        let target = board.library.item(board.waiting)!.laneID
        _ = try board.library.add(WorkItem(projectID: board.site.project.id, laneID: target, title: "on top"), at: .top)
        try board.library.putBack(board.library.newest)
        #expect(board.library.item(board.waiting)?.laneID == board.before.item(board.waiting)?.laneID)
    }

    @Test func aClaimMadeAgainUnderTheSameNameIsNotTheRecordedOne() throws {
        var site = try Site()
        let item = WorkItem(projectID: site.project.id, laneID: site.lane(.todo).id, title: "claimed again")
        let id = try site.library.add(item).id
        try site.library.claim(id, by: "codex")
        let first = site.library.item(id)!.agentSession
        let doing = site.lane(.doing)
        try site.library.acting(as: "claude-code") { try $0.updateLane(doing.id, name: doing.name, status: .todo) }
        let record = site.library.newest

        site.library.release(id)
        try site.library.claim(id, by: "codex")
        let second = site.library.item(id)!.agentSession
        #expect(second != first)
        try site.library.putBack(record)

        #expect(site.library.item(id)?.agentSession == second)
        #expect(site.library.item(id)?.agent == "codex")
        // It still follows what its lane counts as.
        #expect(site.library.item(id)?.status == .doing)
    }

    @Test func aClaimMadeSinceIsKeptEvenWhereTheLaneCountsAsDoneAgain() throws {
        var board = try Reshaped()
        let lane = board.lane("Done").id
        var item = WorkItem(projectID: board.site.project.id, laneID: lane, title: "new claim")
        item.agent = "codex"
        item.agentSession = "working"
        let id = try board.library.add(item).id
        // No lane counts as In Progress now, so the claim leaves it where it is put.
        board.library.move([board.claimed], toLane: lane, before: nil)
        try board.library.claim(board.claimed, by: "antigravity")
        try board.library.putBack(board.library.newest)
        #expect(board.library.item(board.claimed)?.agent == "antigravity")
        #expect(board.library.item(board.claimed)?.status == .done)
        #expect(board.library.item(id)?.agent == "codex")
        #expect(board.library.item(id)?.status == .done)
    }

    @Test func itemsThatArrivedInAnAddedLaneGoToItsNeighbour() throws {
        var site = try Site()
        let id = site.project.id, todo = site.lane(.todo).id
        let doing = site.lane(.doing).id
        try site.library.acting(as: "claude-code") { library in
            let lane = try library.addLane(to: id, name: "Review", status: .doing)
            library.moveLane(lane.id, before: doing)
        }
        let review = site.library.lanes(in: id)[2]
        let arrived = try site.library.add(WorkItem(projectID: id, laneID: review.id, title: "arrived")).id
        let count = site.library.history.count
        try site.library.putBack(site.library.newest)
        #expect(site.library.lane(review.id) == nil)
        #expect(site.library.item(arrived)?.laneID == todo)
        #expect(site.library.item(arrived)?.status == .todo)
        #expect(site.library.history.dropFirst(count).map { [$0.itemID, $0.field, $0.old, $0.new] }
            == [[arrived, "status", "Review", "To Do"]])
    }

    @Test func twoChangesGoBackNewestFirst() throws {
        var site = try Site()
        let original = site.library, id = site.project.id
        try site.rename()
        try site.rename(to: "Much later")
        #expect(site.library.boardHistory.count == 2)
        let first = site.library.boardHistory[0], second = site.library.boardHistory[1]
        site.library.refusal(first)
        try site.library.putBack(second)
        try site.library.putBack(first)
        #expect(site.library.meaning(of: id) == original.meaning(of: id))
        #expect(site.library.states == original.states)
        site.library.refusal(first)
        site.library.refusal(second)
    }

    @Test func aRecordThatIsGoneOrDifferentIsRefused() throws {
        var site = try Site()
        try site.rename()
        var other = site.library.newest
        other.actor = "someone else"
        site.library.refusal(other)
        other = site.library.newest
        other.id = newID()
        site.library.refusal(other)
    }
}

/// A rename of the Backlog lane, with `spoil` made to its record.
private func crafted(_ spoil: (inout Site, inout [Lanes], inout [Lanes], inout [BoardChange.ItemChange]) -> Void) throws -> Site {
    var site = try Site()
    let backlog = site.lane(.backlog).id
    try site.library.acting(as: "claude-code") { try $0.updateLane(backlog, name: "Later", status: .todo) }
    guard case .lanes(var old, var new, var items) = site.library.newest.content else { throw BoardError("No record") }
    spoil(&site, &old, &new, &items)
    site.library.boardHistory[0].content = .lanes(old: old, new: new, items: items)
    return site
}

@Suite struct CraftedLaneRecords {
    @Test func anEmptyLaneListIsRefused() throws {
        var site = try crafted { _, old, _, _ in old = [] }
        site.library.refusal(site.library.newest)
    }

    @Test func duplicateLaneIDsAreRefused() throws {
        var site = try crafted { _, old, _, _ in old[1].id = old[0].id }
        site.library.refusal(site.library.newest)
    }

    @Test func anEmptyLaneNameOrIDIsRefused() throws {
        var site = try crafted { _, old, _, _ in old[1].name = "  " }
        site.library.refusal(site.library.newest)
        site = try crafted { _, old, _, _ in old[1].id = "" }
        site.library.refusal(site.library.newest)
    }

    @Test func anotherProjectsLaneIsRefused() throws {
        var site = try crafted { site, old, _, _ in
            let other = try! site.library.addProject(name: "Other")
            old[1].id = site.library.lanes(in: other.id)[0].id
        }
        site.library.refusal(site.library.newest)
    }

    @Test func aMissingProjectIsRefused() throws {
        var site = try crafted { _, _, _, _ in }
        site.library.boardHistory[0].projectID = "not-there"
        site.library.refusal(site.library.newest)
    }

    @Test func anItemValueNamingALaneOutsideTheOldListIsRefused() throws {
        var site = try crafted { _, _, _, items in items[0].before.laneID = "elsewhere" }
        site.library.refusal(site.library.newest)
    }

    @Test func itemsGoneOrElsewhereAreLeftAloneAndNumbersAreClamped() throws {
        var stranger = ""
        var site = try crafted { site, _, _, items in
            let other = try! site.library.addProject(name: "Other")
            stranger = try! site.library.add(WorkItem(projectID: other.id, title: "stranger")).id
            var elsewhere = items[0]
            elsewhere.id = stranger
            elsewhere.after = BoardChange.ItemState(site.library.item(stranger)!)
            elsewhere.before.agent = "planted"
            var gone = items[0]
            gone.id = "gone"
            // Twice over, which mustn't crash.
            items += [elsewhere, gone, gone, items[0]]
            items[0].before.sortOrder = .max
            items[1].before.sortOrder = .min
            items[1].before.status = .done
        }
        let before = site.library, id = items(of: site.library)[0].id
        try site.library.putBack(site.library.newest)
        #expect(site.library.item(stranger) == before.item(stranger))
        #expect(site.library.item("gone") == nil)
        #expect(site.library.items.count == before.items.count)
        #expect(site.library.item(site.putAway)?.archivedAt == before.item(site.putAway)?.archivedAt)
        #expect(site.library.items.allSatisfy { abs($0.sortOrder) <= 1_000_000_001 })
        #expect(site.library.item(id)?.status == .backlog)
        #expect(try Library(data: site.library.data()) == site.library)
    }

    @Test(arguments: [Int64.min, .max])
    func completionDatesAreClamped(_ date: Int64) throws {
        var site = try crafted { _, old, _, items in
            old[0].status = .done
            items[0].before.completedAt = date
        }
        let id = items(of: site.library)[0].id
        try site.library.putBack(site.library.newest)
        let written = try #require(site.library.item(id)?.completedAt)
        #expect(written >= 0 && written <= now())
    }

    private func items(of library: Library) -> [BoardChange.ItemChange] {
        guard case .lanes(_, _, let items) = library.newest.content else { return [] }
        return items
    }
}

/// `Site` after an agent has made the label "New" and the module "Next".
private func creations() throws -> (Site, label: BoardChange, module: BoardChange) {
    var site = try Site()
    let id = site.project.id
    try site.library.acting(as: "claude-code") { library in
        try library.addTag(to: id, name: "New", color: "blue")
        try library.addModule(to: id, name: "Next")
    }
    return (site, site.library.boardHistory[0], site.library.boardHistory[1])
}

private func revisions<Value>(_ record: BoardChange) -> [BoardChange.Revision<Value>] {
    switch record.content {
    case .labels(let found): found as? [BoardChange.Revision<Value>] ?? []
    case .modules(let found): found as? [BoardChange.Revision<Value>] ?? []
    default: []
    }
}

@Suite struct PuttingBackLabelsAndModules {
    @Test func aCreatedOneIsRemoved() throws {
        var (site, label, module) = try creations()
        let records = site.library.boardHistory
        try site.library.putBack(label)
        try site.library.putBack(module)
        #expect(site.library.tags == [site.tag] && site.library.modules == [site.module])
        #expect(site.library.boardHistory == records)
        site.library.refusal(label)
        site.library.refusal(module)
    }

    @Test func aCreatedOneInUseIsKept() throws {
        var (site, label, module) = try creations()
        var item = site.library.item(site.plain)!
        item.tagIDs = [site.library.tags[1].id]
        item.moduleID = site.library.modules[1].id
        try site.library.update(item)
        // Archived ones count too.
        site.library.setArchived([site.plain], true)
        #expect(site.library.refusal(label).contains("New"))
        #expect(site.library.refusal(module).contains("Next"))
    }

    @Test func aCreatedOneChangedSinceIsKept() throws {
        var (site, label, module) = try creations()
        var tag = site.library.tags[1], group = site.library.modules[1]
        (tag.name, group.description) = ("Newer", "Changed")
        try site.library.update(tag)
        try site.library.update(group)
        site.library.refusal(label)
        site.library.refusal(module)
    }

    @Test func aPinToACreatedModuleGoesWithIt() throws {
        var (site, _, module) = try creations()
        let id = site.library.modules[1].id
        site.library.pins.append(Pin(id: newID(), projectID: site.project.id, kind: "module", itemID: id, sortOrder: 0))
        site.library.togglePin(site.plain)
        try site.library.putBack(module)
        #expect(site.library.pins.map(\.itemID) == [site.plain])
    }

    @Test func aRemovedOneComesBackWithTheSameIDOnItsItems() throws {
        var site = try Site()
        let tag = site.tag, module = site.module
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id); $0.deleteModule(module.id) }
        let other = try site.library.addModule(to: site.project.id, name: "Meanwhile")
        var item = site.library.item(site.putAway)!
        item.moduleID = other.id
        try site.library.update(item)
        for record in site.library.boardHistory { try site.library.putBack(record) }
        #expect(site.library.tags == [tag])
        #expect(site.library.modules.first { $0.id == module.id } == module)
        #expect(site.library.item(site.live)?.tagIDs == [tag.id])
        #expect(site.library.item(site.live)?.moduleID == module.id)
        #expect(site.library.item(site.putAway)?.tagIDs == [tag.id])
        #expect(site.library.item(site.putAway)?.moduleID == other.id)
        #expect(site.library.item(site.plain)?.tagIDs == [] && site.library.item(site.plain)?.moduleID == nil)
        for record in site.library.boardHistory { site.library.refusal(record) }
    }

    @Test func aRemovedLabelWhoseNameIsTakenIsRefused() throws {
        var site = try Site()
        let tag = site.tag
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id) }
        try site.library.addTag(to: site.project.id, name: "bug", color: "blue")
        #expect(site.library.refusal(site.library.newest).contains("Bug"))
    }

    @Test func editedOnesGetTheirOldValuesBack() throws {
        var site = try Site()
        let second = try site.library.addTag(to: site.project.id, name: "Chore", color: "blue")
        let original = site.library.tags, module = site.module
        try site.library.acting(as: "claude-code") { library in
            // The two swap names, which only works if the names are checked at the end.
            library.tags[0].name = "Chore"
            library.tags[1].name = "Bug"
            var changed = module
            (changed.name, changed.description) = ("Other", "Words")
            try library.update(changed)
        }
        for record in site.library.boardHistory { try site.library.putBack(record) }
        #expect(site.library.tags == original && second.name == "Chore")
        #expect(site.library.modules == [module])
    }

    @Test func aRenameBackToATakenNameIsRefused() throws {
        var site = try Site()
        var tag = site.tag
        try site.library.acting(as: "claude-code") { library in
            tag.name = "Defect"
            try library.update(tag)
        }
        try site.library.addTag(to: site.project.id, name: "Bug", color: "blue")
        site.library.refusal(site.library.newest)
    }

    @Test func aPaddedNameIsStillTaken() throws {
        var site = try Site()
        let tag = site.tag
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id) }
        var labels: [BoardChange.Revision<BoardKit.Tag>] = revisions(site.library.newest)
        labels[0].old?.name = " bug "
        site.library.boardHistory[0].content = .labels(labels)
        try site.library.addTag(to: site.project.id, name: "Bug", color: "blue")
        site.library.refusal(site.library.newest)
    }

    @Test func aCreatedOneInAnotherProjectIsRefused() throws {
        var (site, _, _) = try creations()
        let other = try site.library.addProject(name: "Other")
        var tags: [BoardChange.Revision<BoardKit.Tag>] = revisions(site.library.boardHistory[0])
        var groups: [BoardChange.Revision<Module>] = revisions(site.library.boardHistory[1])
        tags[0].new?.projectID = other.id
        groups[0].new?.projectID = other.id
        site.library.boardHistory[0].content = .labels(tags)
        site.library.boardHistory[1].content = .modules(groups)
        for record in site.library.boardHistory { site.library.refusal(record) }
    }

    @Test func aRecordThatHoldsNoChangeIsRefused() throws {
        var site = try Site()
        try site.rename()
        let lanes = site.library.meaning(of: site.project.id)
        let contents: [BoardChange.Content] = [
            .lanes(old: lanes, new: lanes, items: []),
            .labels([.init(old: site.tag, new: site.tag)]),
            .modules([.init(old: site.module, new: site.module)]),
            .labels([]),
            .modules([]),
            .project(name: "Site", wasArchived: false, archived: false),
        ]
        for content in contents {
            site.library.boardHistory[0].content = content
            site.library.refusal(site.library.newest)
        }
    }

    @Test(arguments: ["different ids", "other project", "id used elsewhere", "same id twice", "no name"])
    func aCraftedLabelOrModuleRecordIsRefused(_ fault: String) throws {
        var (site, _, _) = try creations()
        let other = try site.library.addProject(name: "Other")
        let tag = site.tag, module = site.module
        site.library.boardHistory = []
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id); $0.deleteModule(module.id) }
        var tags: [BoardChange.Revision<BoardKit.Tag>] = revisions(site.library.boardHistory[0])
        var groups: [BoardChange.Revision<Module>] = revisions(site.library.boardHistory[1])
        switch fault {
        case "different ids":
            tags[0].new = site.library.tags[0]
            groups[0].new = site.library.modules[0]
        case "other project":
            tags[0].old?.projectID = other.id
            groups[0].old?.projectID = other.id
        case "id used elsewhere":
            site.library.tags.append(BoardKit.Tag(id: tag.id, projectID: other.id, name: "Theirs", color: "red", sortOrder: 0))
            site.library.modules.append(Module(id: module.id, projectID: other.id, name: "Theirs", sortOrder: 0))
        case "same id twice":
            tags += tags
            groups += groups
        default:
            tags[0].old?.name = " "
            groups[0].old?.name = ""
        }
        site.library.boardHistory[0].content = .labels(tags)
        site.library.boardHistory[1].content = .modules(groups)
        for record in site.library.boardHistory { site.library.refusal(record) }
    }
}

@Suite struct PuttingBackProjects {
    @Test func aCreatedProjectIsArchivedWithItsItems() throws {
        var site = try Site()
        let id = try site.library.acting(as: "claude-code") { library in
            let project = try library.addProject(name: "Other")
            _ = try library.add(WorkItem(projectID: project.id, title: "inside"))
            return project.id
        }
        let items = site.library.items
        try site.library.putBack(site.library.newest)
        #expect(site.library.project(id)?.archived == true)
        #expect(site.library.items == items)
        site.library.refusal(site.library.newest)
    }

    @Test(arguments: [false, true])
    func theArchivedFlagGoesBack(_ archived: Bool) throws {
        var site = try Site()
        var project = site.project
        project.archived = !archived
        try site.library.update(project)
        try site.library.acting(as: "claude-code") { library in
            project.archived = archived
            try library.update(project)
        }
        try site.library.putBack(site.library.newest)
        #expect(site.library.project(project.id)?.archived == !archived)
        site.library.refusal(site.library.newest)
    }

    @Test func aCraftedProjectRecordIsRefused() throws {
        var site = try Site()
        _ = try site.library.acting(as: "claude-code") { try $0.addProject(name: "Other") }
        site.library.boardHistory[0].content = .project(name: "Other", wasArchived: nil, archived: true)
        site.library.refusal(site.library.newest)
        site.library.boardHistory[0].content = .project(name: "Other", wasArchived: false, archived: false)
        site.library.refusal(site.library.newest)
        site.library.boardHistory[0].projectID = "not-there"
        site.library.refusal(site.library.newest)
    }
}

@Suite struct SayingWhatChanged {
    @Test func aLaneRecordNamesOldAndNewAndWhatWouldGo() throws {
        var site = try Site()
        let id = site.project.id, todo = site.lane(.todo).id, backlog = site.lane(.backlog).id
        let doing = site.lane(.doing).id
        try site.library.acting(as: "claude-code") { library in
            try library.updateLane(backlog, name: "Later", status: .todo)
            library.moveLane(doing, before: backlog)
            try library.deleteLane(todo)
            try library.addLane(to: id, name: "Review", status: .doing)
        }
        let record = site.library.newest
        for words in ["“Backlog” to “Later”", "To Do, was Backlog", "removed lane “To Do”", "added lane “Review”",
                      "“Backlog”, “In Progress”", "“In Progress”, “Later”"] {
            #expect(record.summary.localizedCaseInsensitiveContains(words), "\(words): \(record.summary)")
        }
        #expect(!record.summary.contains("claude-code"))
        #expect(record.removes == ["Review"])
        let before = Set(site.library.lanes.map(\.name))
        try site.library.putBack(record)
        #expect(before.subtracting(site.library.lanes.map(\.name)).subtracting(["Later"]) == Set(record.removes))
    }

    @Test func labelModuleAndProjectRecordsNameOldAndNew() throws {
        var (site, label, module) = try creations()
        #expect(label.summary.contains("Created label “New”") && label.removes == ["New"])
        #expect(module.summary.contains("Created module “Next”") && module.removes == ["Next"])

        let tag = site.tag, group = site.module
        site.library.boardHistory = []
        try site.library.acting(as: "claude-code") { library in
            var tag = tag, group = group
            (tag.name, tag.color, group.description) = ("Defect", "green", "Words")
            try library.update(tag)
            try library.update(group)
        }
        let edits = site.library.boardHistory
        for words in ["“Bug” to “Defect”", "red", "green"] { #expect(edits[0].summary.contains(words)) }
        #expect(edits[1].summary.contains("“Launch”") && edits[1].summary.contains("“Words”"))
        #expect(edits.allSatisfy { $0.removes.isEmpty })

        site.library.boardHistory = []
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id); $0.deleteModule(group.id) }
        #expect(site.library.boardHistory[0].summary.contains("Removed label “Defect”"))
        #expect(site.library.boardHistory[1].summary.contains("Removed module “Launch”"))
        #expect(site.library.boardHistory.allSatisfy { $0.removes.isEmpty })

        site.library.boardHistory = []
        try site.library.acting(as: "claude-code") { library in
            var project = site.project
            project.archived = true
            try library.update(project)
        }
        #expect(site.library.newest.summary == "Archived the project “Site” (was active)")
        site.library.boardHistory[0].content = .project(name: "Site", wasArchived: true, archived: false)
        #expect(site.library.newest.summary == "Restored the project “Site” (was archived)")
        site.library.boardHistory[0].content = .project(name: "Site", wasArchived: nil, archived: false)
        #expect(site.library.newest.summary == "Created the project “Site”" && site.library.newest.removes == [])
    }

    @Test func textFromARecordStaysOnOneLineWithNothingHidden() throws {
        let nasty = "a\n\n b\u{202E}c\u{200B}\u{2066}d\u{2028}e\u{0}\u{3164}f"
        #expect(BoardChange.shown(nasty) == "a b c d e f")
        #expect(BoardChange.shown(" 👩‍💻 ❤️ café “x” **y** ") == "👩‍💻 ❤️ café “x” **y**")
        #expect(BoardChange.shown("a\u{200D}b") == "a b")
        #expect(BoardChange.shown("a\u{FE0F}\u{FE0F}b") == "a b")
        var site = try Site()
        try site.rename(to: "x\n\u{202E}y")
        #expect(site.library.newest.summary.contains("“x y”"))
        _ = try site.library.acting(as: "claude-code") { try $0.addProject(name: "Other") }
        site.library.boardHistory[1].content = .labels([.init(old: nil, new: BoardKit.Tag(
            projectID: site.project.id, name: "\u{202E}\n", color: "red", sortOrder: 0))])
        #expect(site.library.newest.removes == ["(no visible name)"])
    }
}

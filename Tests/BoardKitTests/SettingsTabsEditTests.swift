import Foundation
import Testing
@testable import BoardKit

/// One project with a claimed, finished item, a label and a module, on a board in a temporary folder.
private struct TabsDesk {
    let store: Store
    let projectID: String
    let itemID: String
    let laneID: String
    let doneLaneID: String
    let tagID: String
    let moduleID: String

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "settings-tabs-\(UUID().uuidString)", directoryHint: .isDirectory)
        store = Store(folder: folder)
        (projectID, itemID, laneID, doneLaneID, tagID, moduleID) = try store.edit { library in
            let project = try library.addProject(name: "Sample")
            let lanes = library.lanes(in: project.id)
            let done = try #require(lanes.first { $0.status == .done })
            let item = try library.add(WorkItem(projectID: project.id, laneID: done.id, title: "Item"))
            // A claim on a finished item, as an imported file can hold.
            let index = try #require(library.items.firstIndex { $0.id == item.id })
            library.items[index].agent = "test agent"
            library.items[index].completedAt = nil
            let tag = try library.addTag(to: project.id, name: "Label", color: "red")
            let module = try library.addModule(to: project.id, name: "Module")
            return (project.id, item.id, lanes[0].id, done.id, tag.id, module.id)
        }.value
    }

    func cleanUp() { try? FileManager.default.removeItem(at: store.folder) }

    var library: Library {
        get throws { try store.load().library }
    }

    var bytes: Data {
        get throws { try Data(contentsOf: store.file) }
    }

    func lane(_ id: String) throws -> Lane { try #require(try library.lane(id)) }
    var tag: BoardKit.Tag { get throws { try #require(try library.tags.first { $0.id == tagID }) } }
    var module: Module { get throws { try #require(try library.module(moduleID)) } }

    /// The same shape as `AppModel.edit`: true when the change was saved.
    func save(_ change: (inout Library) throws -> Void) -> Bool {
        do {
            try store.edit(change)
            return true
        } catch {
            return false
        }
    }

    /// A save made elsewhere while the sheet is open: an agent, an undo, an import.
    func elsewhere(_ change: (inout Library) throws -> Void) throws {
        try store.edit(change)
    }
}

struct SettingsTabsEditTests {
    // MARK: Lanes

    @Test func renamingALaneKeepsWhatItCountsAsMeanwhile() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var name = NameEdit(saved: try desk.lane(desk.laneID).name)
        try desk.elsewhere { try $0.updateLane(desk.laneID, name: "Backlog", status: .doing) }

        name.typed = "Ideas"
        name.commit(save: desk.save) { try $0.renameLane(desk.laneID, to: $1) }

        #expect(try desk.lane(desk.laneID).name == "Ideas")
        #expect(try desk.lane(desk.laneID).status == .doing)
    }

    @Test func renamingADoneLaneLeavesItsItemsAlone() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        let items = try desk.library.items
        var name = NameEdit(saved: try desk.lane(desk.doneLaneID).name)

        name.typed = "Shipped"
        name.commit(save: desk.save) { try $0.renameLane(desk.doneLaneID, to: $1) }

        #expect(try desk.lane(desk.doneLaneID).name == "Shipped")
        #expect(try desk.library.items == items)
    }

    @Test func changingWhatALaneCountsAsKeepsANameGivenMeanwhile() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        try desk.elsewhere { try $0.renameLane(desk.laneID, to: "Renamed") }

        #expect(desk.save { try $0.setStatus(.todo, ofLane: desk.laneID) })

        #expect(try desk.lane(desk.laneID).name == "Renamed")
        #expect(try desk.lane(desk.laneID).status == .todo)
    }

    @Test func choosingWhatALaneAlreadyCountsAsWritesNothing() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        let before = try desk.bytes

        #expect(desk.save { try $0.setStatus(.done, ofLane: desk.doneLaneID) })

        #expect(try desk.bytes == before)
    }

    // MARK: Labels

    @Test func renamingALabelKeepsAColorChosenMeanwhile() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var name = NameEdit(saved: try desk.tag.name)
        try desk.elsewhere { $0.setColor("green", ofTag: desk.tagID) }

        name.typed = "Mine"
        name.commit(save: desk.save) { try $0.renameTag(desk.tagID, to: $1) }

        #expect(try desk.tag.name == "Mine")
        #expect(try desk.tag.color == "green")
    }

    @Test func changingALabelColorKeepsANameGivenMeanwhile() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        try desk.elsewhere { try $0.renameTag(desk.tagID, to: "Theirs") }

        #expect(desk.save { $0.setColor("blue", ofTag: desk.tagID) })

        #expect(try desk.tag.name == "Theirs")
        #expect(try desk.tag.color == "blue")
    }

    // MARK: Modules

    @Test func renamingAModuleKeepsItsArchiveDescriptionAndOrder() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var name = NameEdit(saved: try desk.module.name)
        try desk.elsewhere { library in
            var module = try #require(library.module(desk.moduleID))
            (module.archived, module.description, module.sortOrder) = (true, "About", 7)
            try library.update(module)
        }

        name.typed = "Mine"
        name.commit(save: desk.save) { try $0.renameModule(desk.moduleID, to: $1) }

        let module = try desk.module
        #expect(module.name == "Mine")
        #expect(module.archived)
        #expect(module.description == "About")
        #expect(module.sortOrder == 7)
    }

    // MARK: The typed name

    @Test func nothingTypedWritesNothing() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var name = NameEdit(saved: try desk.module.name)
        try desk.elsewhere { try $0.renameModule(desk.moduleID, to: "Theirs") }
        let before = try desk.bytes
        var tries = 0

        name.commit(save: { tries += 1; return desk.save($0) }) { try $0.renameModule(desk.moduleID, to: $1) }

        #expect(tries == 0)
        #expect(try desk.bytes == before)
    }

    @Test func anUntouchedNameWithSpacesAroundItIsNotWritten() throws {
        var name = NameEdit(saved: " Module ")
        var tries = 0

        name.commit(save: { _ in tries += 1; return true }) { _, _ in }

        #expect(tries == 0)
    }

    @Test func aSaveMadeElsewhereShowsInAFieldNotTyped() throws {
        var name = NameEdit(saved: "Module")

        name.takeIn("Theirs")

        #expect(name.typed == "Theirs")
    }

    @Test func aNameBeingTypedIsKeptWhenASaveLandsElsewhere() throws {
        var name = NameEdit(saved: "Module")
        name.typed = "Mine"

        name.takeIn("Theirs")

        #expect(name.typed == "Mine")
    }

    @Test func theBaselineMovesAfterEachSave() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var name = NameEdit(saved: try desk.module.name)
        name.typed = "  Mine  "
        name.commit(save: desk.save) { try $0.renameModule(desk.moduleID, to: $1) }
        #expect(name.typed == "Mine")
        try desk.elsewhere { try $0.renameModule(desk.moduleID, to: "Later") }
        let before = try desk.bytes

        name.commit(save: desk.save) { try $0.renameModule(desk.moduleID, to: $1) }

        #expect(try desk.bytes == before)
    }

    @Test func aRefusedNameIsPutBackOnceAndLosesNothingElse() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        try desk.elsewhere { _ = try $0.addTag(to: desk.projectID, name: "Taken", color: "blue") }
        var tag = NameEdit(saved: try desk.tag.name)
        var module = NameEdit(saved: try desk.module.name)
        var lane = NameEdit(saved: try desk.lane(desk.laneID).name)
        tag.typed = "Taken"
        module.typed = "   "
        lane.typed = "Ideas"
        var tries = 0
        let save: ((inout Library) throws -> Void) -> Bool = { tries += 1; return desk.save($0) }

        // As on Done or quit: every field saves, one after another, and may be asked a second time.
        for _ in 1...2 {
            tag.commit(save: save) { try $0.renameTag(desk.tagID, to: $1) }
            module.commit(save: save) { try $0.renameModule(desk.moduleID, to: $1) }
            lane.commit(save: save) { try $0.renameLane(desk.laneID, to: $1) }
        }

        #expect(tries == 3)
        #expect(tag.typed == "Label")
        #expect(module.typed == "Module")
        #expect(try desk.tag.name == "Label")
        #expect(try desk.module.name == "Module")
        #expect(try desk.lane(desk.laneID).name == "Ideas")
    }

    @Test func aRecordRemovedMeanwhileIsNotMadeAgain() throws {
        let desk = try TabsDesk()
        defer { desk.cleanUp() }
        var lane = NameEdit(saved: try desk.lane(desk.laneID).name)
        var tag = NameEdit(saved: try desk.tag.name)
        var module = NameEdit(saved: try desk.module.name)
        try desk.elsewhere { library in
            try library.deleteLane(desk.laneID)
            library.deleteTag(desk.tagID)
            library.deleteModule(desk.moduleID)
        }
        let before = try desk.bytes
        (lane.typed, tag.typed, module.typed) = ("A", "B", "C")

        lane.commit(save: desk.save) { try $0.renameLane(desk.laneID, to: $1) }
        tag.commit(save: desk.save) { try $0.renameTag(desk.tagID, to: $1) }
        module.commit(save: desk.save) { try $0.renameModule(desk.moduleID, to: $1) }
        #expect(desk.save { try $0.setStatus(.todo, ofLane: desk.laneID) })
        #expect(desk.save { $0.setColor("blue", ofTag: desk.tagID) })

        #expect(try desk.bytes == before)
    }
}

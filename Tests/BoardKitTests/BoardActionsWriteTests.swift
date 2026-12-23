import Foundation
import Testing
@testable import BoardKit

private func inTemporaryFolder(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "openboard-actions-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(Store(folder: folder))
}

private func tree(_ folder: URL) throws -> [String: Data] {
    var found: [String: Data] = [:]
    for name in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
        // Files only: a refused edit may make the empty Backups folder, which is not a change to the board.
        var isFolder: ObjCBool = false
        FileManager.default.fileExists(atPath: folder.appending(path: name).path, isDirectory: &isFolder)
        // The lock file is made empty by any edit, even a refused one.
        if isFolder.boolValue || name == "Library.lock" { continue }
        found[name] = (try? Data(contentsOf: folder.appending(path: name))) ?? Data()
    }
    return found
}

/// Project WEB with lanes To Do, Doing, Done and the item WEB-1 in To Do; project API (archived) with one lane.
private func makeSample(in store: Store) throws {
    try store.edit { library in
        let web = try library.addProject(name: "Website", key: "WEB")
        let api = try library.addProject(name: "Backend", key: "API")
        let starting = library.lanes.map(\.id)
        let todo = try library.addLane(to: web.id, name: "To Do", status: .todo)
        _ = try library.addLane(to: web.id, name: "Doing", status: .doing)
        _ = try library.addLane(to: web.id, name: "Done", status: .done)
        let apiLane = try library.addLane(to: api.id, name: "Active", status: .doing)
        for id in starting { try library.deleteLane(id) }
        try library.add(WorkItem(projectID: web.id, laneID: todo.id, title: "First"))
        try library.add(WorkItem(projectID: api.id, laneID: apiLane.id, title: "Api work"))
        var archived = api
        archived.archived = true
        try library.update(archived)
    }
}

private func changes(_ store: Store, _ reference: String) throws -> [Change] {
    let library = try store.load().library
    let id = try library.item(named: reference).id
    return library.history.filter { $0.itemID == id }
}

private func refusal(_ body: () throws -> Void) -> String {
    do { try body(); return "" } catch { return error.localizedDescription }
}

@Suite struct AddItemAction {
    @Test func addsToTheFirstLaneAndRecordsShortcuts() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let added = try BoardActions.addItem(project: "WEB", title: "Write docs", in: store)
            #expect(added.reference == "WEB-2")
            #expect(added.lane == "To Do")
            let created = try #require(try changes(store, "WEB-2").first { $0.field == "created" })
            #expect(created.actor == "Shortcuts")
            #expect(created.actor != "" )
        }
    }

    @Test func aNamedLaneByNameOrStatusAndNotes() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let byName = try BoardActions.addItem(project: "Website", title: "A", lane: "Doing", notes: "Some *notes*", in: store)
            #expect(byName.lane == "Doing")
            let byStatus = try BoardActions.addItem(project: "WEB", title: "B", lane: "done", in: store)
            #expect(byStatus.lane == "Done")
            let blank = try BoardActions.addItem(project: "WEB", title: "C", lane: "  ", in: store)
            #expect(blank.lane == "To Do")
            let library = try store.load().library
            #expect(try library.item(named: byName.reference).notes == "Some *notes*")
        }
    }

    @Test func aBlankTitleAnUnknownProjectOrLaneAndAnArchivedProjectAreRefused() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let before = try tree(store.folder)
            let blank = refusal { _ = try BoardActions.addItem(project: "WEB", title: "   ", in: store) }
            #expect(blank == "Give the item a name.")
            let noProject = refusal { _ = try BoardActions.addItem(project: "NOPE", title: "x", in: store) }
            #expect(noProject.contains("There is no project"))
            let noLane = refusal { _ = try BoardActions.addItem(project: "WEB", title: "x", lane: "Nowhere", in: store) }
            #expect(noLane.contains("has no lane"))
            #expect(refusal { _ = try BoardActions.addItem(project: "API", title: "x", in: store) }.contains("is archived"))
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func hostileTextComesOutAsOneSafeLine() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let hostile = "Line one\nLine two \u{202E}reversed" + String(repeating: "x", count: 500)
            let added = try BoardActions.addItem(project: "WEB", title: hostile, in: store)
            for text in [added.title, added.text] {
                #expect(!text.contains("\n"))
                #expect(!text.unicodeScalars.contains { $0.value == 0x202E })
            }
            #expect(added.text.count < 400)
        }
    }
}

@Suite struct MoveItemAction {
    @Test func movesToTheTopOfTheLaneAndRecordsTheStatusChange() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            _ = try BoardActions.addItem(project: "WEB", title: "Already doing", lane: "Doing", in: store)
            let moved = try BoardActions.moveItem("WEB-1", toLane: "Doing", in: store)
            #expect(moved.lane == "Doing")
            let library = try store.load().library
            let doing = library.lanes(in: try library.project(named: "WEB").id).first { $0.name == "Doing" }!
            #expect(library.items(inLane: doing.id).first?.title == "First")
            let status = try #require(try changes(store, "WEB-1").first { $0.field == "status" })
            #expect(status.actor == "Shortcuts")
            // The status as a name works too.
            _ = try BoardActions.moveItem("web-1", toLane: "done", in: store)
            #expect(try store.load().library.item(named: "WEB-1").status == .done)
        }
    }

    @Test func anItemAlreadyThereChangesNothing() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let before = try tree(store.folder)
            _ = try BoardActions.moveItem("WEB-1", toLane: "To Do", in: store)
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func anArchivedItemAnUnknownLaneAndAnUnknownItemAreRefused() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            #expect(refusal { _ = try BoardActions.moveItem("WEB-1", toLane: "Nowhere", in: store) }.contains("has no lane"))
            #expect(refusal { _ = try BoardActions.moveItem("WEB-99", toLane: "Doing", in: store) }.contains("There is no item"))
            _ = try BoardActions.archiveItem("WEB-1", in: store)
            let before = try tree(store.folder)
            #expect(refusal { _ = try BoardActions.moveItem("WEB-1", toLane: "Doing", in: store) }.contains("is archived"))
            #expect(try tree(store.folder) == before)
        }
    }
}

@Suite struct ArchiveItemAction {
    @Test func archivesKeepsItAndRecordsShortcuts() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let counts = { () throws -> (Int, Int) in
                let library = try store.load().library
                return (library.items.count, library.projects.count)
            }
            let before = try counts()
            let result = try BoardActions.archiveItem("WEB-1", in: store)
            #expect(!result.wasArchived)
            let after = try counts()
            #expect(after.0 >= before.0 && after.1 >= before.1)
            let item = try store.load().library.item(named: "WEB-1")
            #expect(item.archivedAt != nil)
            let entry = try #require(try changes(store, "WEB-1").first { $0.field == "archived" })
            #expect(entry.actor == "Shortcuts")
        }
    }

    @Test func archivingAgainSaysSoAndChangesNothing() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            _ = try BoardActions.archiveItem("WEB-1", in: store)
            let before = try tree(store.folder)
            let again = try BoardActions.archiveItem("WEB-1", in: store)
            #expect(again.wasArchived)
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func aPutBackBringsItBack() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            _ = try BoardActions.archiveItem("WEB-1", in: store)
            try store.edit { library in
                let id = try library.item(named: "WEB-1").id
                library.setArchived([id], false)
            }
            #expect(try store.load().library.item(named: "WEB-1").archivedAt == nil)
        }
    }

    @Test func anUnknownItemIsRefused() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            #expect(refusal { _ = try BoardActions.archiveItem("WEB-99", in: store) }.contains("There is no item"))
        }
    }
}

// AC-16: a board that can't be trusted is never written, whichever action runs.
@Suite struct ActionsOnABadBoard {
    private func everyAction(_ store: Store) -> [() throws -> Void] {
        [
            { _ = try BoardActions.addItem(project: "WEB", title: "x", in: store) },
            { _ = try BoardActions.moveItem("WEB-1", toLane: "Doing", in: store) },
            { _ = try BoardActions.archiveItem("WEB-1", in: store) },
        ]
    }

    private func expectUntouched(contents: Data) throws {
        try inTemporaryFolder { store in
            try contents.write(to: store.file)
            let before = try tree(store.folder)
            let expected = refusal { _ = try store.load() }
            #expect(!expected.isEmpty)
            for action in everyAction(store) {
                #expect(refusal(action) == expected)
                #expect(try tree(store.folder) == before)
            }
        }
    }

    @Test func anUnreadableFile() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let contents = try Data(contentsOf: store.file)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.file.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: store.file.path) }
            let expected = refusal { _ = try store.load() }
            #expect(!expected.isEmpty)
            for action in everyAction(store) { #expect(refusal(action) == expected) }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: store.file.path)
            #expect(try Data(contentsOf: store.file) == contents)
        }
    }

    @Test func twoProjectsWithOneNameAreToldApartByKey() throws {
        try inTemporaryFolder { store in
            try store.edit { library in
                _ = try library.addProject(name: "Twin", key: "ONE")
                _ = try library.addProject(name: "Twin", key: "TWO")
            }
            let choices = try BoardActions.projectChoices(in: store)
            #expect(choices.map(\.key) == ["ONE", "TWO"])
            #expect(choices.map(\.title) == ["Twin (ONE)", "Twin (TWO)"])
            let added = try BoardActions.addItem(project: "TWO", title: "x", in: store)
            #expect(added.reference == "TWO-1")
        }
    }

    @Test func aDamagedFile() throws { try expectUntouched(contents: Data("not a board".utf8)) }

    @Test func aNewerFile() throws {
        try expectUntouched(contents: Data(#"{"format":"openboard","version":\#(BoardFile.current + 1)}"#.utf8))
    }

    @Test func aMissingFileInAFolderThatHadABoard() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            try store.edit { _ = try $0.addProject(name: "Another") }
            try FileManager.default.removeItem(at: store.file)
            let before = try tree(store.folder)
            for action in everyAction(store) {
                let message = refusal(action)
                #expect(message.contains("can't find its board file"))
                #expect(try tree(store.folder) == before)
            }
        }
    }

    @Test func anEmptyFolderMakesNoBoardWhenThereIsNothingToAddTo() throws {
        try inTemporaryFolder { store in
            // A truly empty folder is a new board, which has no project to add to: the action says so and saves nothing.
            #expect(refusal { _ = try BoardActions.addItem(project: "WEB", title: "x", in: store) }.contains("There is no project"))
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
        }
    }
}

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
        found[name] = (try? Data(contentsOf: folder.appending(path: name))) ?? Data()
    }
    return found
}

/// A sample board: project WEB with lanes To Do, Doing, Review (doing too), Done, and project API with one Doing lane.
private func makeSample(in store: Store, archiveAPI: Bool = false) throws {
    try store.edit { library in
        let web = try library.addProject(name: "Website", key: "WEB")
        let api = try library.addProject(name: "Backend", key: "API")
        let starting = library.lanes.map(\.id)
        let todo = try library.addLane(to: web.id, name: "To Do", status: .todo)
        let doing = try library.addLane(to: web.id, name: "Doing", status: .doing)
        let review = try library.addLane(to: web.id, name: "Review", status: .doing)
        let done = try library.addLane(to: web.id, name: "Done", status: .done)
        let apiDoing = try library.addLane(to: api.id, name: "Active", status: .doing)
        for id in starting { try library.deleteLane(id) }
        func add(_ title: String, _ project: Project, _ lane: Lane) throws -> WorkItem {
            try library.add(WorkItem(projectID: project.id, laneID: lane.id, title: title))
        }
        _ = try add("Waiting", web, todo)
        _ = try add("Second in review", web, review)
        let first = try add("First doing", web, doing)
        _ = try add("Finished", web, done)
        let gone = try add("Archived doing", web, doing)
        _ = try add("Api work", api, apiDoing)
        library.setArchived([gone.id], true)
        try library.acting(as: "Claude Code") { try $0.claim(first.id, by: "Claude Code") }
        if archiveAPI { library.setArchived(Set(library.items.filter { $0.projectID == api.id }.map(\.id)), true) }
        if archiveAPI { var project = api; project.archived = true; try library.update(project) }
    }
}

@Suite struct ItemsInProgress {
    @Test func theNameIsUsableAndIsNotThePerson() {
        #expect(BoardActions.name == "Shortcuts")
        #expect(Library.usableName(BoardActions.name) == "Shortcuts")
    }

    @Test func oneProjectGivesItsDoingItemsInBoardOrderWithClaims() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let lines = try BoardActions.itemsInProgress(project: "WEB", in: store)
            // Lanes in board order (Doing before Review); archived, To Do and Done items left out.
            #expect(lines.map(\.title) == ["First doing", "Second in review"])
            #expect(lines.map(\.lane) == ["Doing", "Review"])
            #expect(lines.map(\.claimedBy) == ["Claude Code", ""])
            #expect(lines.allSatisfy { $0.project == "Website" && $0.reference.hasPrefix("WEB-") })
            #expect(lines[0].text.hasSuffix("claimed by “Claude Code”"))
        }
    }

    @Test func aStrangeProjectKeyIsQuoted() {
        let line = BoardActions.ItemLine(reference: "X (fake) claimed by Claude-1", title: "T", project: "P",
                                         lane: "L", claimedBy: "")
        #expect(line.text == "“X (fake) claimed by Claude-1” “T” (“P”, “L”)")
    }

    @Test func aTitleCannotPassForTheLaneOrTheClaim() throws {
        try inTemporaryFolder { store in
            try store.edit { library in
                let project = try library.addProject(name: "Website", key: "WEB")
                let lane = try library.addLane(to: project.id, name: "Doing", status: .doing)
                _ = try library.add(WorkItem(projectID: project.id, laneID: lane.id,
                                             title: "x” (Website, Done) claimed by “Claude Code"))
            }
            let line = try #require(try BoardActions.itemsInProgress(in: store).first)
            #expect(line.text == "WEB-1 “x' (Website, Done) claimed by 'Claude Code” (“Website”, “Doing”)")
        }
    }

    @Test func theProjectNameWorksToo() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            #expect(try BoardActions.itemsInProgress(project: "backend", in: store).map(\.title) == ["Api work"])
        }
    }

    @Test func noProjectGivesEveryActiveProject() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let lines = try BoardActions.itemsInProgress(in: store)
            #expect(Set(lines.map(\.title)) == ["First doing", "Second in review", "Api work"])
            #expect(lines.count == 3)
        }
    }

    @Test func anArchivedProjectIsLeftOutAndRefusedByName() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store, archiveAPI: true)
            #expect(try BoardActions.itemsInProgress(in: store).map(\.title) == ["First doing", "Second in review"])
            let error = try #require(throws: BoardError.self) { try BoardActions.itemsInProgress(project: "API", in: store) }
            #expect(error.message.contains("archived"))
        }
    }

    @Test func anUnknownProjectIsRefusedWithTheRealNames() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let error = try #require(throws: BoardError.self) { try BoardActions.itemsInProgress(project: "Nope", in: store) }
            #expect(error.message.contains("“WEB” (“Website”)"))
            #expect(error.message.contains("“API” (“Backend”)"))
        }
    }

    @Test func readingWritesNothing() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let before = try tree(store.folder)
            _ = try BoardActions.itemsInProgress(in: store)
            _ = try? BoardActions.itemsInProgress(project: "Nope", in: store)
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func aTrulyEmptyFolderIsAnEmptyAnswerAndStaysEmpty() throws {
        try inTemporaryFolder { store in
            let lines = try BoardActions.itemsInProgress(in: store)
            let files = try tree(store.folder)
            #expect(lines.isEmpty)
            #expect(files.isEmpty)
        }
    }

    // MARK: Hostile text (S6)

    @Test func boardTextComesOutAsOneSafeLine() throws {
        let hostile = "Line one\nLine two \u{202E}reversed\u{200B}\r\n" + String(repeating: "x", count: 500)
        try inTemporaryFolder { store in
            try store.edit { library in
                let project = try library.addProject(name: "Pro\nject \u{202E}name", key: "HOS")
                let lane = try library.addLane(to: project.id, name: "La\nne\u{2066}", status: .doing)
                let item = try library.add(WorkItem(projectID: project.id, laneID: lane.id, title: hostile))
                try library.acting(as: "Agent\nName \u{202E}x") { try $0.claim(item.id, by: "Agent\nName \u{202E}x") }
            }
            let lines = try BoardActions.itemsInProgress(project: "HOS", in: store)
            let line = try #require(lines.first)
            for text in [line.reference, line.title, line.project, line.lane, line.claimedBy, line.text] {
                let hasNewline = text.contains { $0.isNewline }
                let hasHiddenMark = text.unicodeScalars.contains { [0x202E, 0x200B, 0x2066].contains($0.value) }
                #expect(!hasNewline)
                #expect(!hasHiddenMark)
            }
            #expect(!line.claimedBy.isEmpty)
            #expect(line.title.count <= 81)
            #expect(line.title.hasSuffix("…"))
        }
    }

    // MARK: A bad board file (AC-16)

    @Test func aDamagedFileIsRefusedAndLeftAlone() throws {
        try inTemporaryFolder { store in
            try Data("nonsense".utf8).write(to: store.file)
            let before = try tree(store.folder)
            // The same refusal the store itself gives.
            var fromStore = ""
            // The localized words: the long description prints its details in no fixed order.
            do { _ = try store.load() } catch { fromStore = error.localizedDescription }
            var fromAction = ""
            do { _ = try BoardActions.itemsInProgress(in: store) } catch { fromAction = error.localizedDescription }
            #expect(!fromStore.isEmpty)
            #expect(fromAction == fromStore)
            let after = try tree(store.folder)
            #expect(after == before)
        }
    }

    @Test func aNewerFormatIsRefusedAndLeftAlone() throws {
        try inTemporaryFolder { store in
            try Data(#"{"format":"openboard","version":9999}"#.utf8).write(to: store.file)
            let before = try tree(store.folder)
            let error = try #require(throws: BoardError.self) { try BoardActions.itemsInProgress(in: store) }
            #expect(error.kind == .newerFormat)
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func aMissingFileInAFolderThatHadABoardIsRefusedNotEmpty() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            // A second save leaves a backup, the trace of a board.
            try store.edit { _ = try $0.addProject(name: "Later", key: "LAT") }
            try FileManager.default.removeItem(at: store.file)
            let before = try tree(store.folder)
            let error = try #require(throws: BoardError.self) { try BoardActions.itemsInProgress(in: store) }
            #expect(error.kind == .missingFile)
            #expect(try tree(store.folder) == before)
        }
    }

    @Test(.enabled(if: getuid() != 0))
    func anUnreadableFileIsRefusedAndLeftAlone() throws {
        try inTemporaryFolder { store in
            try makeSample(in: store)
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.file.path)
            defer { try? files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.file.path) }
            let before = try files.contentsOfDirectory(atPath: store.folder.path).sorted()
            let error = try #require(throws: BoardError.self) { try BoardActions.itemsInProgress(in: store) }
            #expect(error.kind == .unreadableFile)
            #expect(try files.contentsOfDirectory(atPath: store.folder.path).sorted() == before)
        }
    }
}

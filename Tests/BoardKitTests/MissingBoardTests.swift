import Foundation
import Testing
@testable import BoardKit

/// The smallest PNG there is: one clear pixel.
private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

private func inTemporaryFolder(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "openboard-missing-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(Store(folder: folder))
}

/// Everything in the folder, with what each file holds.
private func tree(_ folder: URL) throws -> [String: Data] {
    var found: [String: Data] = [:]
    for name in try FileManager.default.subpathsOfDirectory(atPath: folder.path) {
        found[name] = (try? Data(contentsOf: folder.appending(path: name))) ?? Data()
    }
    return found
}

@discardableResult
private func put(_ contents: Data = Data("x".utf8), at path: String, in store: Store) throws -> URL {
    let url = store.folder.appending(path: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try contents.write(to: url)
    return url
}

private func addProject(_ library: inout Library) throws {
    _ = try library.addProject(name: "New")
}

/// Loading and saving both fail, the change never runs, and nothing on disk differs.
private func expectRefused(_ store: Store, known: Store.Snapshot = Store.Snapshot()) throws {
    let before = try tree(store.folder)
    var ran = false
    #expect(throws: BoardError.self) { try store.load(known: known) }
    #expect(throws: BoardError.self) { try store.edit(known: known) { ran = true; try addProject(&$0) } }
    #expect(!ran)
    #expect(try tree(store.folder) == before)
}

private func message(of store: Store) throws -> String {
    try #require(throws: BoardError.self) { try store.load() }.message
}

@Suite struct MissingBoardFile {
    @Test(arguments: ["Backups/Library 2026-01-01.json", "Backups/Before format 16.json", "Backups/mine.JSON",
                      "Images/0b6f8a52-0000-4000-8000-000000000000.png", "Images/notes.txt"])
    func aTraceOfABoardRefusesLoadAndSave(trace: String) throws {
        try inTemporaryFolder { store in
            try put(at: trace, in: store)
            try expectRefused(store)
        }
    }

    @Test func theMessageSaysWhatHappenedAndWhatToDo() throws {
        try inTemporaryFolder { store in
            try put(at: "Backups/Library 2026-01-01.json", in: store)
            var store = store
            store.home = store.folder.path
            let text = try message(of: store)
            for part in ["can't find its board file, ~/Library.json", "Nothing has been written", "To put a backup back",
                         "~/Backups", "To start afresh", "~/Images", "open OpenBoard again"] {
                #expect(text.contains(part), "\(part): \(text)")
            }
            #expect(!text.contains(store.folder.path))
        }
    }

    /// What there is to put back differs, and the message has to be true of each.
    @Test(arguments: ["Images/a.png", "Backups/Before format 16.json", nil])
    func theMessageDoesNotPromiseABackupThatIsNotThere(trace: String?) throws {
        try inTemporaryFolder { store in
            var known = Store.Snapshot()
            if let trace {
                try put(at: trace, in: store)
            } else {
                known = try store.edit { try addProject(&$0) }.after
                try FileManager.default.removeItem(at: store.file)
            }
            let text = try #require(throws: BoardError.self) { try store.load(known: known) }.message
            for part in ["If there is a “Library <date>.json” in", "from before that day's first save",
                         "If there is none, there is no daily backup to put back", "whichever of them is there"] {
                #expect(text.contains(part), "\(part): \(text)")
            }
        }
    }

    @Test func theAdviceIsNotTheOneForADamagedFile() throws {
        try inTemporaryFolder { store in
            try put(at: "Images/a.png", in: store)
            let error = try #require(throws: BoardError.self) { try store.load() }
            #expect(error.kind == .missingFile)
            let failure = LoadFailure(error)
            #expect(failure.kind == .missing)
            #expect(failure.message == error.message)
            #expect(failure.advice == "OpenBoard won't start an empty board over one that was here.")
        }
    }

    /// An old image that no backup names would go at the app's next start, if a save had made an empty board here.
    @Test func noImageIsRemoved() throws {
        try inTemporaryFolder { store in
            let image = try put(png, at: "Images/\(newID()).png", in: store)
            try put(at: "Backups/Library 2026-01-01.json", in: store)
            try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-200_000)], ofItemAtPath: image.path)
            #expect(throws: BoardError.self) { try store.edit { try addProject(&$0) } }
            store.removeUnusedImages()
            #expect(FileManager.default.fileExists(atPath: image.path))
        }
    }

    /// The first save makes no backup and there is no image, so only what was loaded tells that there was a board.
    @Test(arguments: [true, false]) func aLoadedBoardWhoseFileVanishesIsRefused(afterASave: Bool) throws {
        try inTemporaryFolder { store in
            let saved = try store.edit { try addProject(&$0) }.after
            let known = afterASave ? saved : try store.load()
            try FileManager.default.removeItem(at: store.file)
            try expectRefused(store, known: known)
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
        }
    }

    /// The save's own look-up fails, so the snapshot has no version, and it was still a board.
    @Test func aSaveWhoseVersionIsUnknownStillCountsAsLoaded() throws {
        try inTemporaryFolder { store in
            let file = store.file
            let real = store.lookUp
            var faulty = store
            faulty.lookUp = { url in
                if url.path == file.path, FileManager.default.fileExists(atPath: file.path) { throw POSIXError(.EIO) }
                return try real(url)
            }
            let saved = try faulty.edit { try addProject(&$0) }.after
            try FileManager.default.removeItem(at: store.file)
            try expectRefused(store, known: saved)
        }
    }

    @Test func aBoardReadInASnapshotStaysRefusedUntilTheFileIsBack() throws {
        try inTemporaryFolder { store in
            let known = try store.edit { try addProject(&$0) }.after
            let bytes = try Data(contentsOf: store.file)
            try FileManager.default.removeItem(at: store.file)
            try expectRefused(store, known: known)
            try bytes.write(to: store.file)
            #expect(try store.load(known: known).library == known.library)
        }
    }

    @Test(.enabled(if: getuid() != 0), arguments: ["Backups", "Images"])
    func aFolderThatCannotBeListedIsNotAnEmptyBoard(name: String) throws {
        try inTemporaryFolder { store in
            let folder = store.folder.appending(path: name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.path)
            defer { try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

            #expect(throws: BoardError.self) { try store.load() }
            #expect(throws: BoardError.self) { try store.edit { try addProject(&$0) } }
            #expect(!files.fileExists(atPath: store.file.path))
        }
    }

    @Test(arguments: ["Backups", "Images"]) func aFileWhereAFolderShouldBeIsNotAnEmptyBoard(name: String) throws {
        try inTemporaryFolder { store in
            try put(at: name, in: store)
            try expectRefused(store)
        }
    }

    /// A link to a disk that is not there can't be listed.
    @Test(arguments: ["Backups", "Images"]) func aLinkToNothingIsNotAnEmptyBoard(name: String) throws {
        try inTemporaryFolder { store in
            try FileManager.default.createSymbolicLink(
                at: store.folder.appending(path: name), withDestinationURL: store.folder.appending(path: "Gone"))
            #expect(throws: BoardError.self) { try store.load() }
            #expect(throws: (any Error).self) { try store.edit { try addProject(&$0) } }
            #expect(!FileManager.default.fileExists(atPath: store.file.path))
        }
    }

    @Test func backupsBehindALinkAreSeen() throws {
        try inTemporaryFolder { store in
            try put(at: "Elsewhere/Library 2026-01-01.json", in: store)
            try FileManager.default.createSymbolicLink(
                at: store.backups, withDestinationURL: store.folder.appending(path: "Elsewhere"))
            #expect(try message(of: store).contains("can't find its board file"))
        }
    }

    @Test(arguments: [true, false]) func aNewFolderIsAnEmptyBoard(withLeftovers: Bool) throws {
        try inTemporaryFolder { store in
            if withLeftovers {
                for name in [".DS_Store", "Library.lock", "Backups/.DS_Store", "Images/.DS_Store"] { try put(at: name, in: store) }
            }
            #expect(try store.load().library == Library())
            try store.edit { try addProject(&$0) }
            #expect(try store.load().library.projects.count == 1)
        }
    }
}

/// What the app does to import a file: it reads it, images and all, inside the edit. Throws what the edit threw.
private func importing(_ export: Data, into store: Store, known: Store.Snapshot = Store.Snapshot()) throws {
    var refusal: (any Error)?
    let shown = try ImportPreview(data: export, board: (try? store.load().library) ?? Library())
    _ = store.importing(export, shown: shown) { change in
        do {
            try store.edit(known: known, change)
        } catch {
            refusal = error
        }
        return refusal == nil
    }
    if let refusal { throw refusal }
}

/// An export holding one item with one image, and that image.
private func export(pictureID: String = newID()) throws -> (Data, Picture) {
    var library = Library()
    let project = try library.addProject(name: "Site")
    let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
    let picture = Picture(id: pictureID, name: "shot", format: .png, createdAt: now())
    try library.add(picture, to: id)
    return (try library.data(version: BoardFile.exported, images: [picture.id: png]), picture)
}

@Suite struct ImportingOntoAMissingOrNewBoard {
    @Test(arguments: [true, false]) func aNewFolderTakesAnImportWithImages(withEmptyBackups: Bool) throws {
        try inTemporaryFolder { store in
            if withEmptyBackups { try FileManager.default.createDirectory(at: store.backups, withIntermediateDirectories: true) }
            let (data, picture) = try export()
            try importing(data, into: store)
            #expect(try store.load().library.items.map(\.images) == [[picture]])
            #expect(try Data(contentsOf: store.file(of: picture)) == png)
        }
    }

    /// The app's import: `save` is the locked edit, and `inside` stands in for a fault after the file has been read.
    private func appImport(
        _ data: Data, into store: Store, then inside: () throws -> Void = {}
    ) -> Library? {
        // Every file these tests give can be previewed, so a failure here is a fault and must not pass as a refusal.
        let shown: ImportPreview
        do {
            shown = try ImportPreview(data: data, board: (try? store.load().library) ?? Library())
        } catch {
            Issue.record(error)
            return nil
        }
        return store.importing(data, shown: shown) { change in
            (try? store.edit { library in
                try change(&library)
                try inside()
            }) != nil
        }
    }

    /// Two items with one image each.
    private func twoImages() throws -> (Data, [Picture]) {
        var library = Library()
        let project = try library.addProject(name: "Site")
        var pictures: [Picture] = []
        for title in ["One", "Two"] {
            let id = try library.add(WorkItem(projectID: project.id, title: title)).id
            let picture = Picture(id: newID(), name: title, format: .png, createdAt: now())
            try library.add(picture, to: id)
            pictures.append(picture)
        }
        let files = Dictionary(uniqueKeysWithValues: pictures.map { ($0.id, png) })
        return (try library.data(version: BoardFile.exported, images: files), pictures)
    }

    private func imageFiles(_ store: Store) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: store.folder.appending(path: "Images").path)) ?? []).sorted()
    }

    @Test func anImportThatIsSavedKeepsItsImages() throws {
        try inTemporaryFolder { store in
            let (data, pictures) = try twoImages()
            #expect(appImport(data, into: store)?.items.count == 2)
            #expect(imageFiles(store) == pictures.map { "\($0.id).png" }.sorted())
        }
    }

    @Test func aBackupThatFailsLeavesNoImageTheImportMade() throws {
        try inTemporaryFolder { store in
            try store.edit { try addProject(&$0) }
            let (data, pictures) = try twoImages()
            let mine = png + Data("mine".utf8)
            try put(mine, at: "Images/\(pictures[0].id).png", in: store)
            let board = try Data(contentsOf: store.file)
            let real = store.lookUp
            var faulty = store
            faulty.lookUp = { url in
                if url.deletingLastPathComponent().lastPathComponent == "Backups" { throw POSIXError(.EIO) }
                return try real(url)
            }

            #expect(appImport(data, into: faulty) == nil)

            #expect(imageFiles(store) == ["\(pictures[0].id).png"])
            #expect(try Data(contentsOf: store.file(of: pictures[0])) == mine)
            #expect(try Data(contentsOf: store.file) == board)
        }
    }

    @Test(.enabled(if: getuid() != 0)) func aBoardThatCannotBeWrittenInANewFolderStaysNew() throws {
        try inTemporaryFolder { store in
            let (data, _) = try twoImages()
            let files = FileManager.default
            defer { try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: store.folder.path) }

            let taken = appImport(data, into: store) {
                // The images are written by now. Only the board's own folder is closed to writing.
                try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: store.folder.path)
            }

            #expect(taken == nil)
            #expect(!files.fileExists(atPath: store.file.path))
            #expect(imageFiles(store).isEmpty)
            #expect(try store.load().library == Library())
        }
    }

    @Test func aLaterImageThatCannotBeWrittenTakesTheEarlierOnesWithIt() throws {
        try inTemporaryFolder { store in
            let (data, pictures) = try twoImages()
            let second = "\(pictures[1].id).png"
            var full = store
            full.writeImage = { data, url in
                if url.lastPathComponent == second { throw POSIXError(.ENOSPC) }
                try data.write(to: url, options: .atomic)
            }

            #expect(appImport(data, into: full) == nil)

            #expect(imageFiles(store).isEmpty)
            #expect(try store.load().library == Library())
        }
    }

    @Test func anImportThatWillNotSaveWritesNothing() throws {
        try inTemporaryFolder { store in
            try put(at: "Backups/Library 2026-01-01.json", in: store)
            let (data, _) = try export()
            let before = try tree(store.folder)
            #expect(throws: BoardError.self) { try importing(data, into: store) }
            #expect(try tree(store.folder) == before)
        }
    }

    @Test func anImageWhoseIdIsNotOursIsNotWritten() throws {
        try inTemporaryFolder { store in
            let (data, _) = try export(pictureID: "../../evil")
            try importing(data, into: store)
            #expect(try store.load().library.items.map(\.images) == [[]])
            #expect(!FileManager.default.fileExists(atPath: store.folder.appending(path: "Images").path))
        }
    }

    @Test func anImageThatIsThereIsNotWrittenOver() throws {
        try inTemporaryFolder { store in
            try store.edit { try addProject(&$0) }
            let (data, picture) = try export()
            let mine = png + Data("mine".utf8)
            try put(mine, at: "Images/\(picture.id).png", in: store)
            try importing(data, into: store)
            #expect(try Data(contentsOf: store.file(of: picture)) == mine)
        }
    }
}

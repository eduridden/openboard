import Foundation
import Testing
@testable import BoardKit

/// AC-16: an import that will not save writes no image and no board file. Here the board loads and the save fails.
@Suite struct FaultAnImportWhoseSaveFails {
    private static let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

    private static func export() throws -> Data {
        var library = Library()
        let project = try library.addProject(name: "Imported")
        let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
        let picture = Picture(id: newID(), name: "shot", format: .png, createdAt: now())
        try library.add(picture, to: id)
        return try library.data(version: BoardFile.exported, images: [picture.id: pixel])
    }

    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "gap-fault-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private static func images(_ store: Store) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: store.images.path)) ?? []
    }

    @Test func onABoardThatIsThereWritesNoImage() throws {
        let store = Store(folder: Self.folder())
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try store.edit { _ = try $0.addProject(name: "Mine") }
        let bytes = try Data(contentsOf: store.file)
        // The day's backup can't be looked up, so the save stops after the change has run.
        var faulty = store
        let real = store.lookUp
        faulty.lookUp = { url in
            if url.lastPathComponent.hasPrefix("Library 2") { throw POSIXError(.EIO) }
            return try real(url)
        }
        let data = try Self.export()

        var written = 0
        let shown = try ImportPreview(data: data, board: store.load().library)
        let failed = faulty.importing(data, shown: shown) { change in
            do {
                try faulty.edit { library in
                    try change(&library)
                    written = Self.images(store).count
                }
                return true
            } catch {
                return false
            }
        }

        // The image was there when the save failed, so its absence below is the clean-up.
        #expect(written == 1)
        #expect(failed == nil)
        #expect(try Data(contentsOf: store.file) == bytes)
        #expect(Self.images(store) == [])
        // A retry once the fault is gone: does it go through, with one image file?
        let retried = store.importing(data, shown: shown) { change in (try? store.edit(change)) != nil }
        #expect(retried != nil)
        #expect(try store.load().library.items.map(\.images.count) == [1])
        #expect(Self.images(store).count == 1)
    }

    @Test(.enabled(if: getuid() != 0)) func ontoANewFolderWritesNoImageAndLeavesItUsable() throws {
        let store = Store(folder: Self.folder())
        let files = FileManager.default
        try files.createDirectory(at: store.images, withIntermediateDirectories: true)
        defer {
            try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: store.folder.path)
            try? files.removeItem(at: store.folder)
        }
        let data = try Self.export()

        var written = 0
        let failed = store.importing(data, shown: try ImportPreview(data: data, board: store.load().library)) { change in
            do {
                try store.edit { library in
                    try change(&library)
                    written = Self.images(store).count
                    // The board file can't be written from here on; `Images` still can.
                    try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: store.folder.path)
                }
                return true
            } catch {
                return false
            }
        }
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: store.folder.path)

        #expect(written == 1)
        #expect(failed == nil)
        #expect(!files.fileExists(atPath: store.file.path))
        #expect(Self.images(store) == [])
        // What follows from an image left behind: is the new folder still a board that can be started?
        #expect(throws: Never.self) { try store.load() }
    }
}

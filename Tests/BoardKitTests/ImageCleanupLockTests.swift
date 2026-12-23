import Foundation
import Testing
@testable import BoardKit

private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

/// A saved board, and one image no item has, old enough to be cleaned up.
private struct Desk {
    let store = Store(folder: FileManager.default.temporaryDirectory.appending(path: "image-cleanup-\(UUID().uuidString)"))
    let unused: Picture

    init() throws {
        try store.edit { _ = try $0.addProject(name: "Site") }
        unused = try store.save(image: png, name: "unused")
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-200_000)], ofItemAtPath: store.file(of: unused).path)
    }

    func remove() { try? FileManager.default.removeItem(at: store.folder) }

    var isThere: Bool { FileManager.default.fileExists(atPath: store.file(of: unused).path) }
}

@Suite struct TheImageCleanUpTakesTheLock {
    @Test func nothingIsDeletedWhileSomeoneElseHoldsIt() throws {
        let desk = try Desk()
        defer { desk.remove() }
        let descriptor = open(desk.store.folder.appending(path: "Library.lock").path, O_CREAT | O_RDWR, 0o600)
        defer { close(descriptor) }
        #expect(flock(descriptor, LOCK_EX) == 0)

        let done = DispatchSemaphore(value: 0)
        let store = desk.store
        Thread.detachNewThread {
            store.removeUnusedImages()
            done.signal()
        }
        #expect(done.wait(timeout: .now() + 0.5) == .timedOut)
        #expect(desk.isThere)

        #expect(flock(descriptor, LOCK_UN) == 0)
        #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(!desk.isThere)
    }

    @Test func itAndAnEditBothFinish() throws {
        let desk = try Desk()
        defer { desk.remove() }
        let group = DispatchGroup()
        let store = desk.store
        for _ in 0..<20 {
            group.enter()
            Thread.detachNewThread {
                store.removeUnusedImages()
                group.leave()
            }
            group.enter()
            Thread.detachNewThread {
                _ = try? store.edit { _ = try $0.addProject(name: "More \(UUID().uuidString)") }
                group.leave()
            }
        }
        #expect(group.wait(timeout: .now() + 30) == .success)
        #expect(try store.load().library.projects.count == 21)
        #expect(!desk.isThere)
    }

    @Test func aFolderThatIsNotThereIsNotMade() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "image-cleanup-\(UUID().uuidString)")
        Store(folder: folder).removeUnusedImages()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func withoutABoardFileNothingIsDeletedOrMade() throws {
        let desk = try Desk()
        defer { desk.remove() }
        try FileManager.default.removeItem(at: desk.store.file)
        try FileManager.default.removeItem(at: desk.store.folder.appending(path: "Library.lock"))
        desk.store.removeUnusedImages()
        #expect(desk.isThere)
        #expect(!FileManager.default.fileExists(atPath: desk.store.folder.appending(path: "Library.lock").path))
    }

    @Test func aBackupThatCannotBeReadStopsIt() throws {
        let desk = try Desk()
        defer { desk.remove() }
        // A folder where a backup would be can't be read as one.
        try FileManager.default.createDirectory(
            at: desk.store.backups.appending(path: "Library 2026-01-01.json"), withIntermediateDirectories: true)
        desk.store.removeUnusedImages()
        #expect(desk.isThere)
    }
}

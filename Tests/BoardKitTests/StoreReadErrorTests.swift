import Foundation
import Synchronization
import Testing

@testable import BoardKit

/// A file that can't be looked up is not a missing file: nothing is loaded as empty, and nothing is written over it.
@Suite struct StoreReadErrorTests {
    private final class Counter: Sendable {
        private let count = Mutex(0)
        var value: Int { count.withLock { $0 } }
        @discardableResult func add() -> Int { count.withLock { $0 += 1; return $0 } }
    }

    private func inTemporaryFolder(_ body: (Store) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "openboard-read-error-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(Store(folder: folder))
    }

    /// A board with one project, saved the ordinary way, so the next save is the first one that makes a backup.
    private func saveBoard(in store: Store) throws -> Data {
        try store.edit { _ = try $0.addProject(name: "First") }
        return try Data(contentsOf: store.file)
    }

    private func backupNames(_ store: Store) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: store.backups.path).sorted()
    }

    private func addSecond(to library: inout Library) throws {
        _ = try library.addProject(name: "Second")
    }

    /// `store`, where looking up its data file fails with a disk error whenever `fails` says so.
    private func faulty(_ store: Store, when fails: @escaping @Sendable () -> Bool) -> Store {
        let library = store.file.path
        let real = store.lookUp
        var faulty = store
        faulty.lookUp = { url in
            if url.path == library, fails() { throw POSIXError(.EIO) }
            return try real(url)
        }
        return faulty
    }

    @Test(.enabled(if: getuid() != 0))
    func anUnreadableFolderIsNotAnEmptyBoard() throws {
        try inTemporaryFolder { store in
            let bytes = try saveBoard(in: store)
            let copies = try backupNames(store)
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: store.folder.path)
            defer { try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: store.folder.path) }

            let error = try #require(throws: (any Error).self) { try store.load() }
            #expect(LoadFailure(error).kind == .other)
            #expect(throws: (any Error).self) { try store.edit { try addSecond(to: &$0) } }

            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: store.folder.path)
            #expect(try Data(contentsOf: store.file) == bytes)
            #expect(try backupNames(store) == copies)
        }
    }

    /// The messages go on screen and to agents, so they don't carry the user's name. The temporary folder stands in for
    /// the home folder here.
    @Test func messagesShortenTheHomeFolder() throws {
        try inTemporaryFolder { store in
            _ = try saveBoard(in: store)
            var faulty = faulty(store) { true }
            faulty.home = store.folder.path

            let read = try #require(throws: BoardError.self) { try faulty.load() }
            #expect(read.message.hasPrefix("OpenBoard can't read ~/Library.json: "))
            #expect(!read.message.contains(store.folder.path))

            // A folder where the lock file goes, so it can't be opened.
            var unlockable = store
            unlockable.home = store.folder.path
            let lock = store.folder.appending(path: "Library.lock")
            try FileManager.default.removeItem(at: lock)
            try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
            let write = try #require(throws: BoardError.self) { try unlockable.edit { try addSecond(to: &$0) } }
            #expect(write.message == "OpenBoard can't write to ~.")

            // A folder whose name only starts like the home folder's is not inside it.
            unlockable.home = String(store.folder.path.dropLast())
            let other = try #require(throws: BoardError.self) { try unlockable.edit { try addSecond(to: &$0) } }
            #expect(other.message == "OpenBoard can't write to \(store.folder.path).")
        }
    }

    @Test func aFailedLookUpStopsTheLoadAndTheSaveBeforeTheChange() throws {
        try inTemporaryFolder { store in
            let bytes = try saveBoard(in: store)
            let faulty = faulty(store) { true }
            let ran = Counter()

            #expect(throws: BoardError.self) { try faulty.load() }
            #expect(throws: BoardError.self) {
                try faulty.edit { ran.add(); try addSecond(to: &$0) }
            }
            #expect(ran.value == 0)
            #expect(try Data(contentsOf: store.file) == bytes)
            #expect(try backupNames(store).isEmpty)
        }
    }

    /// The load's look-up works and the backup's fails: without the backup, nothing may be written.
    @Test func aFailedLookUpBeforeTheBackupStopsTheSave() throws {
        try inTemporaryFolder { store in
            let bytes = try saveBoard(in: store)
            let ran = Counter()
            let faulty = faulty(store) { ran.value > 0 }

            #expect(throws: BoardError.self) {
                try faulty.edit { ran.add(); try addSecond(to: &$0) }
            }
            #expect(ran.value == 1)
            #expect(try Data(contentsOf: store.file) == bytes)
            #expect(try backupNames(store).isEmpty)
        }
    }

    @Test(arguments: [true, false])
    func noFileIsAnEmptyBoardAndTheFirstSaveMakesIt(folderExists: Bool) throws {
        try inTemporaryFolder { temporary in
            let store = folderExists ? temporary : Store(folder: temporary.folder.appending(path: "New"))

            #expect(try store.load().library == Library())
            try store.edit { try addSecond(to: &$0) }
            #expect(try store.load().library.projects.map(\.name) == ["Second"])
        }
    }

    /// Failing a save that is already on disk would make an agent send its change again.
    @Test func aFailedLookUpAfterTheSaveStillReportsTheSave() throws {
        try inTemporaryFolder { store in
            let bytes = try saveBoard(in: store)
            let library = store.file
            let failures = Counter()
            let real = store.lookUp
            var faulty = store
            // Fails only once the file has been written over.
            faulty.lookUp = { url in
                if url.path == library.path, try Data(contentsOf: library) != bytes {
                    failures.add()
                    throw POSIXError(.EIO)
                }
                return try real(url)
            }

            let result = try faulty.edit { try addSecond(to: &$0) }

            #expect(failures.value == 1)
            for snapshot in [try store.load(), try store.load(known: result.after)] {
                #expect(snapshot.library.projects.map(\.name) == ["First", "Second"])
            }
        }
    }
}

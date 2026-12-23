import Foundation

/// The library's file on disk, with a copy kept for each of the last two weeks it was used.
///
/// The app and any number of agents' servers use the file at once. Every edit holds a lock while it reads the newest
/// file, changes it, and writes it back, so no one's work is overwritten by an older copy.
public struct Store: Sendable {
    public let folder: URL
    public var file: URL { folder.appending(path: "Library.json") }
    public var backups: URL { folder.appending(path: "Backups") }

    public init(folder: URL) { self.folder = folder }

    /// How a file's details are looked up. Tests replace it to stand in for a disk or permission fault.
    var lookUp: @Sendable (URL) throws -> [FileAttributeKey: Any] = {
        try FileManager.default.attributesOfItem(atPath: $0.path)
    }

    /// How an image's file is written. Tests replace it to stand in for a full disk.
    var writeImage: @Sendable (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }

    /// The folder that messages show as `~`. Tests replace it.
    var home = NSHomeDirectory()

    /// Where the app keeps its data. `OPENBOARD_DATA` names another folder, for tests.
    public static var standard: Store {
        let folder = ProcessInfo.processInfo.environment["OPENBOARD_DATA"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Store(folder: folder ?? support.appending(path: "OpenBoard Native", directoryHint: .isDirectory))
    }

    /// The library as it was in one version of the file.
    public struct Snapshot: Sendable {
        public var library = Library()
        var version: Version?
        /// The format the file was in.
        var format = BoardFile.current
        /// Whether there was a file, so that its going is noticed. A save can leave `version` unknown.
        var wasLoaded = false

        public init() {}
    }

    /// Tells one version of the file from the next. Every save makes a new file, so the inode changes too.
    struct Version: Equatable, Sendable {
        var modified: Date?
        var inode: Int?
        var size: Int?
    }

    /// `known` if the file hasn't changed since, else the file as it is now. An empty library when there is no file yet.
    /// Throws when there is one it can't look up or read, and leaves that file alone. Throws too when the file is gone
    /// from a folder that had a board.
    public func load(known: Snapshot = Snapshot()) throws -> Snapshot {
        // The version is taken first: if a save lands between the two lines, the next load reads the file again.
        let version = try version(orNewBoardAfter: known)
        // No version is either no file or one not known since the last save, so `known` can't stand in for it.
        if version != nil, version == known.version { return known }
        var snapshot = Snapshot()
        if version != nil {
            let data: Data
            do { data = try Data(contentsOf: file) } catch { throw readError(file, error) }
            snapshot.library = try Library(data: data)
            snapshot.format = try JSONDecoder().decode(Header.self, from: data).version
            snapshot.version = version
            snapshot.wasLoaded = true
        }
        return snapshot
    }

    /// Runs `change` on the newest library and saves the result. If it throws, nothing is saved.
    /// `before` is what the change was made to, which differs from `known` when someone else has saved since.
    @discardableResult
    public func edit<Value>(
        known: Snapshot = Snapshot(), _ change: (inout Library) throws -> Value
    ) throws -> (value: Value, before: Library, after: Snapshot) {
        // Looked at before anything is made, so a missing file leaves the folder as it was. `load` looks again, locked.
        _ = try version(orNewBoardAfter: known)
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        return try locked {
            var snapshot = try load(known: known)
            let before = snapshot.library
            let value = try change(&snapshot.library)
            if snapshot.library != before {
                try backUp()
                if snapshot.format < BoardFile.current { try keepOriginal(format: snapshot.format) }
                try snapshot.library.data().write(to: file, options: .atomic)
                // The save is done, so a failed look-up must not fail it: an unknown version makes the next load read.
                snapshot.version = try? version()
                snapshot.format = BoardFile.current
                snapshot.wasLoaded = true
            }
            return (value, before, snapshot)
        }
    }

    private struct Header: Decodable { var version: Int }

    private func version() throws -> Version? {
        guard let found = try attributes(of: file) else { return nil }
        return Version(modified: found[.modificationDate] as? Date,
                       inode: (found[.systemFileNumber] as? NSNumber)?.intValue,
                       size: (found[.size] as? NSNumber)?.intValue)
    }

    /// The file's version, or `nil` for a board not made yet. A missing file is not that when `known` was read from
    /// one, or when backups or images are left: saving an empty board over them would lose it, so it throws.
    private func version(orNewBoardAfter known: Snapshot) throws -> Version? {
        if let found = try version() { return found }
        guard try known.wasLoaded || hasTracesOfABoard() else { return nil }
        // Another process's first save may have landed since the look above.
        if let found = try version() { return found }
        throw BoardError("""
            OpenBoard can't find its board file, \(shown(file)), though there was a board here. Nothing has been written. \
            To put a backup back: If there is a “Library <date>.json” in \(shown(backups)), copy the newest one to \
            \(shown(file)), then open OpenBoard again. It holds the board from before that day's first save. \
            If there is none, there is no daily backup to put back. To start afresh, move \(shown(backups)) and \
            \(shown(images)), whichever of them is there, somewhere else, quit OpenBoard and your agent apps, then open \
            OpenBoard again.
            """, kind: .missingFile)
    }

    private func hasTracesOfABoard() throws -> Bool {
        try names(in: backups).contains { $0.lowercased().hasSuffix(".json") }
            || names(in: images).contains { $0 != ".DS_Store" }
    }

    /// What is in a folder: nothing only when there is no folder. One that can't be listed is thrown.
    private func names(in folder: URL) throws -> [String] {
        guard try attributes(of: folder) != nil else { return [] }
        do {
            return try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            throw readError(folder, error)
        }
    }

    /// `nil` only when there is no such file. Any other failure is thrown, so it is never taken for an empty board.
    private func attributes(of url: URL) throws -> [FileAttributeKey: Any]? {
        do {
            return try lookUp(url)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        } catch {
            throw readError(url, error)
        }
    }

    private func readError(_ url: URL, _ error: any Error) -> BoardError {
        BoardError("OpenBoard can't read \(shown(url)): \(error.localizedDescription)", kind: .unreadableFile)
    }

    /// The path as a message gives it, without the home folder's name in it.
    private func shown(_ url: URL) -> String {
        let path = url.path
        return path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// The lock is on a file of its own, because saving replaces the library's file. The system drops it if a process dies.
    private func locked<Value>(_ body: () throws -> Value) throws -> Value {
        let descriptor = open(folder.appending(path: "Library.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw BoardError("OpenBoard can't write to \(shown(folder)).") }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else { throw BoardError("OpenBoard can't lock its data file.") }
        }
        return try body()
    }

    /// Copies a file from an older version of the app before it's first saved in the new format. This copy is kept for good.
    private func keepOriginal(format: Int) throws {
        let copy = backups.appending(path: "Before format \(BoardFile.current).json")
        if try attributes(of: copy) == nil { try FileManager.default.copyItem(at: file, to: copy) }
    }

    /// Copies the file as it was before the day's first save.
    private func backUp(keeping count: Int = 14) throws {
        let copy = backups.appending(path: "Library \(Day.today).json")
        let files = FileManager.default
        guard try attributes(of: file) != nil, try attributes(of: copy) == nil else { return }
        try files.copyItem(at: file, to: copy)
        let old = try files.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Library ") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(count)
        for file in old { try files.removeItem(at: file) }
    }
}

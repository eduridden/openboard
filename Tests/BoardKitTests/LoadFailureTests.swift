import Foundation
import Testing
@testable import BoardKit

/// Puts `contents` where the library should be, hands `check` the failure that loading it gives, and sees that
/// neither a load nor an edit changes the file.
private func failure(loading contents: Data, _ check: (LoadFailure) -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let store = Store(folder: folder)
    try contents.write(to: store.file)
    do {
        _ = try store.load()
        Issue.record("The file loaded.")
    } catch {
        check(LoadFailure(error))
    }
    #expect(throws: (any Error).self) { try store.edit { try $0.addProject(name: "New") } }
    #expect(try Data(contentsOf: store.file) == contents)
}

private func expectNoBackupAdvice(_ error: any Error) {
    let failure = LoadFailure(error)
    #expect(failure.kind == .other)
    #expect(failure.message == error.localizedDescription)
    #expect(failure.advice.contains("hasn't been changed"))
    #expect(!failure.advice.lowercased().contains("backup"))
}

@Suite struct LoadFailureAdvice {
    @Test func aNewerFileGetsNoBackupAdvice() throws {
        let format = BoardFile.current + 1
        try failure(loading: Data(#"{"format":"openboard","version":\#(format)}"#.utf8)) { failure in
            #expect(failure.kind == .newer)
            #expect(failure.message == "This file is from a newer OpenBoard (format \(format)).")
            #expect(failure.advice.contains("newer OpenBoard"))
            #expect(failure.advice.contains("hasn't been changed"))
            #expect(!failure.advice.lowercased().contains("backup"))
        }
    }

    @Test(arguments: ["nonsense", "", #"{"format":"x","projects":[],"tasks":[]}"#, #"{"format":"openboard","version":1}"#])
    func aDamagedFileGetsTheBackupsAdvice(contents: String) throws {
        try failure(loading: Data(contents.utf8)) { failure in
            #expect(failure.kind == .damaged)
            #expect(failure.advice.contains("Backups folder"))
        }
    }

    @Test func anythingElseGetsNoBackupAdvice() throws {
        expectNoBackupAdvice(BoardError("OpenBoard can't lock its data file."))
        let missing = FileManager.default.temporaryDirectory.appending(path: newID())
        let error = try #require(throws: (any Error).self) { try Data(contentsOf: missing) }
        expectNoBackupAdvice(error)
    }
}

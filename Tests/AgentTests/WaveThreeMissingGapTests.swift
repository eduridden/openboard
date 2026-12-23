import Foundation
import Testing
@testable import BoardKit
@testable import openboard_mcp

/// A board saved exactly once, so it has no backup and no image: only having loaded it tells that it was there.
struct OnceSavedBoard {
    /// Stands for the home folder, so that a message with the full path in it can be seen.
    let home = FileManager.default.temporaryDirectory.appending(path: "gap-missing-\(newID())", directoryHint: .isDirectory)
    var store: Store

    init() throws {
        store = Store(folder: home.appending(path: "data", directoryHint: .isDirectory))
        store.home = home.path
        try store.edit { library in
            let project = try library.addProject(name: "Gap", key: "GAP")
            _ = try library.add(WorkItem(projectID: project.id, title: "One"))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.backups.path).isEmpty)
    }

    func remove() { try? FileManager.default.removeItem(at: home) }

    /// Every file and folder of the board, with what each file holds.
    func tree() throws -> [String: Data] {
        var found: [String: Data] = [:]
        for name in try FileManager.default.subpathsOfDirectory(atPath: store.folder.path) {
            found[name] = (try? Data(contentsOf: store.folder.appending(path: name))) ?? Data()
        }
        return found
    }

    func call(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) throws {
        let tool = try #require(Tools.all.first { $0.name == name })
        _ = try tools.call(tool, arguments)
    }

    func refusal(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) -> BoardError? {
        do { try call(&tools, name, arguments); return nil } catch { return error as? BoardError }
    }
}

@Suite struct AProcessThatLoadedAOnceSavedBoard {
    /// What the process did with the board before the file vanished.
    enum Did: CaseIterable, Sendable { case read, writeThatChangedNothing, write }

    @Test(arguments: Did.allCases) func isRefusedUntilTheFileIsBack(_ did: Did) throws {
        let board = try OnceSavedBoard()
        defer { board.remove() }
        var agent = Tools(store: board.store)
        agent.introduce("claude-code")
        switch did {
        case .read: try board.call(&agent, "get_item", ["id": "GAP-1"])
        case .writeThatChangedNothing: try board.call(&agent, "release_item", ["id": "GAP-1"])
        case .write: try board.call(&agent, "claim_item", ["id": "GAP-1"])
        }
        let bytes = try Data(contentsOf: board.store.file)
        // The first write of a day makes a backup, which would be a trace of its own.
        try? FileManager.default.removeItem(at: board.store.backups)
        try FileManager.default.removeItem(at: board.store.file)
        let picture = board.home.appending(path: "shot.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: picture)
        let before = try board.tree()

        for _ in 1...2 {
            // `attach_image` is the one tool that writes a file outside the edit.
            for (tool, arguments): (String, JSONValue) in [
                ("list_projects", [:]), ("create_project", ["name": "Fresh"]),
                ("attach_image", ["id": "GAP-1", "path": .string(picture.path)]),
            ] {
                let error = try #require(board.refusal(&agent, tool, arguments), "\(tool) went through")
                #expect(error.kind == .missingFile)
                #expect(error.message.contains("~/data/Library.json"), "\(error.message)")
                #expect(!error.message.contains(board.home.path), "\(error.message)")
            }
        }
        #expect(try board.tree() == before)

        try bytes.write(to: board.store.file)
        #expect(board.refusal(&agent, "list_projects", [:]) == nil)
        if did == .write {
            // The claim is still this process's own.
            #expect(board.refusal(&agent, "release_item", ["id": "GAP-1"]) == nil)
        }
    }

    @Test func aBoardLinkThatLeadsNowhereIsNotAnEmptyBoard() throws {
        let board = try OnceSavedBoard()
        defer { board.remove() }
        try FileManager.default.removeItem(at: board.store.file)
        let gone = board.home.appending(path: "gone/Library.json")
        try FileManager.default.createSymbolicLink(at: board.store.file, withDestinationURL: gone)
        var agent = Tools(store: board.store)
        #expect(throws: (any Error).self) { try board.call(&agent, "create_project", ["name": "Fresh"]) }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: board.store.file.path) == gone.path)
    }
}

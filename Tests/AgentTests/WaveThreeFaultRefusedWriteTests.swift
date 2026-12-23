import Foundation
import Testing
@testable import BoardKit
@testable import openboard_mcp

/// AC-13: a process whose only call was a refused write has loaded the board too.
@Suite struct FaultABoardSeenOnlyByARefusedCall {
    @Test(arguments: ["claim_item", "release_item", "get_item"])
    func isStillRefusedWhenItsFileVanishes(tool: String) throws {
        let board = try OnceSavedBoard()
        defer { board.remove() }
        var agent = Tools(store: board.store)
        agent.introduce("claude-code")
        // Refused: there is no GAP-9.
        #expect(board.refusal(&agent, tool, ["id": "GAP-9"]) != nil)
        try FileManager.default.removeItem(at: board.store.file)

        #expect(board.refusal(&agent, "create_project", ["name": "Fresh"])?.kind == .missingFile)
        #expect(!FileManager.default.fileExists(atPath: board.store.file.path))
    }
}

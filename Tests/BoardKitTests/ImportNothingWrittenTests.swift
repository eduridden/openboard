import Foundation
import Testing
@testable import BoardKit

/// An export of one item with one image.
private func export() throws -> Data {
    var library = Library()
    let project = try library.addProject(name: "Imported")
    let id = try library.add(WorkItem(projectID: project.id, title: "One")).id
    let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!
    let picture = Picture(id: newID(), name: "shot", format: .png, createdAt: now())
    try library.add(picture, to: id)
    return try library.data(version: BoardFile.exported, images: [picture.id: png])
}

@Suite struct ChoosingAFileToImport {
    /// Looking and then cancelling leaves a new folder as it was, so the next start is an empty board.
    @Test func writesNothingAtAll() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "import-choose-\(UUID().uuidString)")
        let store = Store(folder: root.appending(path: "data"))
        defer { try? FileManager.default.removeItem(at: root) }

        let preview = try ImportPreview(data: export(), board: store.load().library)

        #expect(!preview.needsConfirmation)
        #expect(!FileManager.default.fileExists(atPath: root.path))
        #expect(try store.load().library == Library())
    }

    @Test func aFileThatCannotBeReadIsRefused() throws {
        #expect(throws: DecodingError.self) { try ImportPreview(data: Data("{ not json".utf8), board: Library()) }
        #expect(throws: BoardError.self) { try ImportPreview(data: Data(#"{"version": 14}"#.utf8), board: Library()) }
    }
}

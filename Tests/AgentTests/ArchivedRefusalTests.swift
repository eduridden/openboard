import Foundation
import Testing
@testable import BoardKit
@testable import openboard_mcp

/// Project "Release" (REL) with an archived item REL-1 that has a link and an image.
private struct ArchivedBoard {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    let store: Store
    let png: URL

    init() throws {
        store = Store(folder: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        png = folder.appending(path: "shot.png")
        try Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!.write(to: png)
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }

    /// Makes REL-1, with a link and an image, and archives it unless told not to.
    func setUp(archive: Bool = true) throws {
        var tools = Tools(store: store)
        try call(&tools, "create_project", ["name": "Release"])
        try call(&tools, "create_items", ["project": "REL", "items": [["title": "One", "links": [["url": "example.com"]]]]])
        try call(&tools, "attach_image", ["id": "REL-1", "path": .string(png.path)])
        if archive { try call(&tools, "archive_item", ["id": "REL-1"]) }
    }

    func call(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) throws {
        _ = try tools.call(try #require(Tools.all.first { $0.name == name }), arguments)
    }

    func refusal(_ tools: inout Tools, _ name: String, _ arguments: JSONValue) -> String {
        do { try call(&tools, name, arguments); return "" } catch { return error.localizedDescription }
    }

    var bytes: Data { get throws { try Data(contentsOf: store.file) } }

    var imageFiles: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Images").path))?.sorted() ?? []
    }
}

private let refusalText = "“REL-1” is archived. Bring it back with restore_item first."

@Suite struct AnArchivedItemThroughTheServer {
    /// The refusal, with the board and the image files as they were and nothing counted as saved.
    private func isRefused(_ name: String, _ arguments: JSONValue) throws {
        let board = try ArchivedBoard()
        defer { board.remove() }
        try board.setUp()
        var tools = Tools(store: board.store)
        let bytes = try board.bytes, images = board.imageFiles
        #expect(board.refusal(&tools, name, arguments) == refusalText)
        #expect(try board.bytes == bytes)
        #expect(board.imageFiles == images)
        #expect(tools.actedWrites == 0)
    }

    @Test func updateItemIsRefused() throws {
        try isRefused("update_item", ["id": "REL-1", "title": "New"])
    }

    @Test func editLinkIsRefused() throws {
        try isRefused("edit_link", ["id": "REL-1", "link": "example.com", "title": "New"])
        // Being archived is said before anything about the link.
        try isRefused("edit_link", ["id": "REL-1", "link": "nope"])
    }

    @Test func renameImageIsRefused() throws {
        try isRefused("rename_image", ["id": "REL-1", "image": "1", "name": "New"])
        try isRefused("rename_image", ["id": "REL-1", "image": "9", "name": "New"])
    }

    @Test func attachImageIsRefusedBeforeAnythingIsReadOrSaved() throws {
        let board = try ArchivedBoard()
        defer { board.remove() }
        try board.setUp()
        var tools = Tools(store: board.store)
        let bytes = try board.bytes, images = board.imageFiles
        #expect(board.refusal(&tools, "attach_image", ["id": "REL-1", "path": .string(board.png.path)]) == refusalText)
        // A file that isn't there is never looked at.
        #expect(board.refusal(&tools, "attach_image", ["id": "REL-1", "path": "/no/such/file.png"]) == refusalText)
        #expect(try board.bytes == bytes)
        #expect(board.imageFiles == images)
    }

    @Test func attachImageRemovesItsFileWhenTheItemIsArchivedMeanwhile() throws {
        let board = try ArchivedBoard()
        defer { board.remove() }
        try board.setUp(archive: false)
        var store = board.store
        let folder = board.folder
        // Someone else archives the item after the first look and before the write.
        store.writeImage = { data, url in
            try data.write(to: url, options: .atomic)
            try Store(folder: folder).edit { library in library.setArchived([library.items[0].id], true) }
        }
        var tools = Tools(store: store)
        let images = board.imageFiles
        #expect(board.refusal(&tools, "attach_image", ["id": "REL-1", "path": .string(board.png.path)]) == refusalText)
        #expect(board.imageFiles == images)
        #expect(try Store(folder: folder).load().library.items[0].images.count == 1)
        #expect(tools.actedWrites == 0)
    }
}

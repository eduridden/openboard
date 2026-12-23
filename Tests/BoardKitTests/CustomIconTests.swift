import Foundation
import Testing
@testable import BoardKit

struct CustomIconTests {
    private func store(with files: [String]) throws -> Store {
        let store = Store(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        try FileManager.default.createDirectory(at: store.icons, withIntermediateDirectories: true)
        for file in files { try Data("<svg/>".utf8).write(to: store.icons.appending(path: file)) }
        return store
    }

    @Test func listsOnlyTheSVGFilesByName() throws {
        let store = try store(with: ["Kite.svg", "Anchor.SVG", "notes.txt", ".hidden.svg"])
        defer { try? FileManager.default.removeItem(at: store.folder) }
        #expect(store.customIcons().map(CustomIcon.name) == ["Anchor", "Kite"])
    }

    @Test func findsTheFileForAStoredIcon() throws {
        let store = try store(with: ["Paper Kite.svg"])
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let files = store.customIconFiles()
        #expect(files["custom:Paper Kite"]?.lastPathComponent == "Paper Kite.svg")
        #expect(files["custom:Gone"] == nil)
        #expect(files["Paper Kite"] == nil)
    }

    @Test func aStoredIconNeverReachesOutsideTheFolder() throws {
        let store = try store(with: [])
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try Data("<svg/>".utf8).write(to: store.folder.appending(path: "outside.svg"))
        #expect(store.customIconFiles()["custom:../outside"] == nil)
    }

    @Test func noFolderMeansNoIcons() {
        let store = Store(folder: URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory))
        #expect(store.customIcons().isEmpty)
    }
}

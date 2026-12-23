import Foundation
import Testing
@testable import BoardKit

/// How long the image clean-up takes, nearly all of it with the board locked. It runs only when asked, and asserts no time:
/// `OPENBOARD_MEASURE=1 swift test --filter ImageCleanupTiming`
@Suite struct ImageCleanupTiming {
    private static let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

    @Test(.enabled(if: ProcessInfo.processInfo.environment["OPENBOARD_MEASURE"] != nil), arguments: [50, 300])
    func holdTime(pictures: Int) throws {
        let store = Store(folder: FileManager.default.temporaryDirectory.appending(path: newID()))
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try store.edit { _ = try $0.addProject(name: "Sample", key: "SAM") }
        let saved = try (0..<pictures).map { try store.save(image: Self.pixel, name: "shot \($0)") }
        try store.edit { library in
            let project = library.projects[0].id
            let notes = String(repeating: "Sample notes for a timing run. ", count: 40)
            for number in 0..<1_500 {
                var item = WorkItem(projectID: project, title: "Item \(number)")
                item.notes = notes
                item.number = number + 1
                if number < saved.count { item.images = [saved[number]] }
                // Straight onto the list: adding 1,500 one at a time takes minutes and is not what is timed.
                library.items.append(item)
            }
        }
        for day in 1...14 {
            try FileManager.default.copyItem(at: store.file, to: store.backups.appending(path: "Library 2026-01-\(day).json"))
        }
        let twoDaysAgo = Date.now.addingTimeInterval(-172_800)
        for picture in saved {
            try FileManager.default.setAttributes([.modificationDate: twoDaysAgo], ofItemAtPath: store.file(of: picture).path)
        }
        let size = try Data(contentsOf: store.file).count
        let time = ContinuousClock().measure { store.removeUnusedImages() }
        print("Clean-up: \(pictures) old images, board \(size / 1_000_000) MB, 14 backups: \(time)")
    }
}

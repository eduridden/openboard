import Foundation
import Testing
@testable import BoardKit

/// The smallest PNG there is: one clear pixel.
private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

private struct Exported: Decodable { var image_files: [String: Data]? }

private func ids(in file: Data) throws -> Set<String> {
    Set(try JSONDecoder().decode(Exported.self, from: file).image_files?.keys.map { $0 } ?? [])
}

private func withStore(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(Store(folder: folder))
}

/// A new item holding one good image per name.
private func item(
    _ title: String, images names: [String], in projectID: String, _ library: inout Library, _ store: Store
) throws -> (id: String, pictures: [Picture]) {
    let id = try library.add(WorkItem(projectID: projectID, title: title)).id
    let pictures = try names.map { try store.save(image: png, name: $0) }
    for picture in pictures { try library.add(picture, to: id) }
    return (id, pictures)
}

private func export(_ store: Store, _ library: Library, only: String? = nil) throws -> (file: Data, leftOut: [String]) {
    var leftOut: [String] = []
    let file = try store.export(library, only: only) { leftOut.append("\($0.id) \($1.id)") }
    return (file, leftOut.sorted())
}

@Suite struct ExportImages {
    @Test func imagesThatCannotGoInAreReportedAndTheRestAreKept() throws {
        try withStore { store in
            var library = Library()
            let project = try library.addProject(name: "Site")
            let deleted = try item("One", images: ["gone", "good 1"], in: project.id, &library, store)
            let unreadable = try item("Two", images: ["locked", "good 2"], in: project.id, &library, store)
            let wrong = try item("Three", images: ["not a png", "good 3"], in: project.id, &library, store)
            let locked = store.file(of: unreadable.pictures[0]).path
            try FileManager.default.removeItem(at: store.file(of: deleted.pictures[0]))
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked) }
            // A JPEG under a .png name is an image, but import would refuse it.
            try Data([0xFF, 0xD8, 0xFF, 0xE0]).write(to: store.file(of: wrong.pictures[0]))

            let result = try export(store, library)

            let bad = [deleted, unreadable, wrong]
            #expect(result.leftOut == bad.map { "\($0.id) \($0.pictures[0].id)" }.sorted())
            #expect(try ids(in: result.file) == Set(bad.map { $0.pictures[1].id }))
        }
    }

    @Test func anImageOverTheSizeImportTakesIsLeftOut() throws {
        try withStore { store in
            var library = Library()
            let project = try library.addProject(name: "Site")
            let big = try item("One", images: ["big"], in: project.id, &library, store)
            try (png + Data(count: Store.largestImage)).write(to: store.file(of: big.pictures[0]))

            let result = try export(store, library)

            #expect(result.leftOut == ["\(big.id) \(big.pictures[0].id)"])
            #expect(try ids(in: result.file).isEmpty)
        }
    }

    @Test(arguments: [1, 10, 11]) func theMessageNamesUpToTenImages(count: Int) {
        let message = Store.leftOutMessage((1...count).map { "OB-\($0) shot" })
        let lines = message.split(separator: "\n").map(String.init)
        #expect(lines.first == (count == 1 ? "1 image is missing from the export:" : "\(count) images are missing from the export:"))
        #expect(lines.filter { $0.hasPrefix("OB-") } == (1...min(count, 10)).map { "OB-\($0) shot" })
        #expect(lines.contains("and 1 more") == (count == 11))
        #expect(lines.last == "The file was saved without \(count == 1 ? "it" : "them").")
    }

    @Test func goodImagesReportNothingAndAProjectReportsOnlyItsOwn() throws {
        try withStore { store in
            var library = Library()
            let site = try library.addProject(name: "Site"), app = try library.addProject(name: "App")
            let first = try item("One", images: ["a", "b"], in: site.id, &library, store)
            let second = try item("Two", images: ["c", "d"], in: app.id, &library, store)
            #expect(try export(store, library).leftOut.isEmpty)
            #expect(try export(store, library, only: site.id).leftOut.isEmpty)

            try FileManager.default.removeItem(at: store.file(of: first.pictures[0]))
            try FileManager.default.removeItem(at: store.file(of: second.pictures[0]))
            let result = try export(store, library, only: site.id)

            #expect(result.leftOut == ["\(first.id) \(first.pictures[0].id)"])
            #expect(try ids(in: result.file) == [first.pictures[1].id])
        }
    }
}

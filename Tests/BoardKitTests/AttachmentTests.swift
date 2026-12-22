import Foundation
import Testing
@testable import BoardKit

/// The smallest PNG there is: one clear pixel.
private let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!

private func withStore(_ body: (Store) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: newID())
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(Store(folder: folder))
}

private func library() throws -> (Library, item: String) {
    var library = Library()
    let project = try library.addProject(name: "Site")
    let item = try library.add(WorkItem(projectID: project.id, title: "One")).id
    return (library, item)
}

@Suite struct Attachments {
    @Test func addresses() throws {
        #expect(try WebLink(" example.com/a ").url.absoluteString == "https://example.com/a")
        #expect(try WebLink("https://www.example.com/").name == "example.com")
        #expect(try WebLink("mailto:a@example.com").name == "a@example.com")
        #expect(try WebLink("http://localhost:3000/x", title: " Local ").name == "Local")
        for bad in ["", "two words", "file:///etc/hosts", "javascript:alert(1)", "https://", "ssh://host", "mailto:nobody"] {
            #expect(throws: BoardError.self, "\(bad)") { try WebLink(bad) }
        }
    }

    @Test func linksSaveSearchAndShowInHistory() throws {
        var (library, id) = try library()
        try library.add(WebLink("example.com/spec", title: "Spec"), to: id)
        try library.add(WebLink("example.org"), to: id)
        #expect(throws: BoardError.self) { try library.add(WebLink("https://example.org"), to: id) }
        #expect(try Library(data: library.data()) == library)
        #expect(library.search("spec").count == 1 && library.search("example.org").count == 1)
        var link = library.item(id)!.links[0]
        link.title = "Plan"
        try library.update(link, on: id)
        var item = library.item(id)!
        item.links.removeLast()
        try library.update(item)
        let history = library.history(of: id).filter { $0.field == "link" }
        #expect(history.map(\.new) == ["", "Plan (https://example.com/spec)", "https://example.org", "Spec (https://example.com/spec)"])
        #expect(history[0].old == "https://example.org")
    }

    @Test func openBoardReadsTheLinksAndTheirOtherKindsAreKept() throws {
        var (library, id) = try library()
        library.links = [
            ["id": "a", "source_item": .string(id), "kind": "evidence", "target_item": .null, "target_ref": "https://example.com", "created_at": 5],
            ["id": "b", "source_item": .string(id), "kind": "evidence", "target_item": .null, "target_ref": "/tmp/log.txt", "created_at": 5],
        ]
        let loaded = try Library(data: library.data())
        #expect(loaded.item(id)!.links.map(\.id) == ["a"] && loaded.links.count == 1)
        let saved = try JSONDecoder().decode(BoardFile.self, from: loaded.data())
        #expect(saved.links.count == 2 && saved.links.contains { $0["target_ref"] == "https://example.com" && $0["kind"] == "evidence" })
    }

    @Test func imagesAreFilesBesideTheLibrary() throws {
        try withStore { store in
            let (start, id) = try library()
            try store.edit { $0 = start }
            let picture = try store.save(image: png, name: "dot.png")
            try store.edit { try $0.add(picture, to: id) }
            let item = try store.load().library.item(id)!
            #expect(item.images == [picture] && picture.format == .png)
            #expect(try Data(contentsOf: store.file(of: picture)) == png)
            #expect(throws: BoardError.self) { try store.save(image: Data("not an image".utf8), name: "x.png") }
            #expect(throws: BoardError.self) { try store.save(image: png + Data(count: Store.largestImage), name: "big.png") }
        }
    }

    @Test func exportsCarryImagesToAnotherMac() throws {
        try withStore { here in
            try withStore { there in
                var (library, id) = try library()
                let picture = try here.save(image: png, name: "dot.png")
                try library.add(picture, to: id)
                let file = try here.export(library)
                #expect(try JSONDecoder().decode(BoardFile.self, from: file).version == 14)
                let read = try there.read(export: file)
                #expect(read == library)
                #expect(try Data(contentsOf: there.file(of: picture)) == png)
            }
        }
    }

    @Test func namesFromOutsideCannotLeaveTheFolder() throws {
        var (library, id) = try library()
        try library.add(Picture(id: "../../evil", name: "x", format: .png, createdAt: 0), to: id)
        #expect(try Library(data: library.data()).item(id)!.images.isEmpty)
    }

    @Test func onlyImagesNothingNeedsAreCleanedUp() throws {
        try withStore { store in
            let (start, id) = try library()
            try store.edit { $0 = start }
            let kept = try store.save(image: png, name: "kept"), backedUp = try store.save(image: png, name: "backed up")
            let unused = try store.save(image: png, name: "unused"), new = try store.save(image: png, name: "new")
            try store.edit { try $0.add(kept, to: id) }
            try Data("{\"\(backedUp.id)\"}".utf8).write(to: store.backups.appending(path: "Library 2026-01-01.json"))
            for picture in [kept, backedUp, unused] {
                try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-200_000)], ofItemAtPath: store.file(of: picture).path)
            }
            store.removeUnusedImages()
            let left = [kept, backedUp, unused, new].filter { FileManager.default.fileExists(atPath: store.file(of: $0).path) }
            #expect(left == [kept, backedUp, new])
        }
    }

    @Test func theFileFromBeforeImagesIsKept() throws {
        try withStore { store in
            let old = try library().0
            try store.edit { _ = try $0.addProject(name: "Today's copy is taken already") }
            try old.data(version: 14).write(to: store.file)
            let copy = store.backups.appending(path: "Before format 15.json")
            #expect(try store.load().library == old && !FileManager.default.fileExists(atPath: copy.path))
            try store.edit { _ = try $0.addProject(name: "New") }
            try store.edit { _ = try $0.addProject(name: "Newer") }
            #expect(try Library(data: Data(contentsOf: copy)) == old)
            #expect(try store.load().library.projects.count == 3)
        }
    }

    /// What an app or server from before images does with this version's file.
    @Test func olderCopiesRefuseTheFile() throws {
        let file = try JSONDecoder().decode(JSONValue.self, from: Library().data())
        #expect(file["version"] == 15)
    }
}

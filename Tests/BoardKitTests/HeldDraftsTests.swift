import Foundation
import Testing
@testable import BoardKit

/// A board with two items, and typing held for both.
private struct Desk {
    var library = Library()
    var drafts = HeldDrafts()
    let replaced: String
    let other: String

    init() throws {
        let project = try library.addProject(name: "Site")
        var ids: [String] = []
        for title in ["Replaced", "Other"] {
            var item = WorkItem(projectID: project.id, title: title)
            item.notes = "saved"
            ids.append(try library.add(item).id)
        }
        (replaced, other) = (ids[0], ids[1])
        for id in ids {
            var draft = NotesDraft(saved: "saved")
            draft.typed = "typing"
            drafts.hold(draft, for: id)
        }
    }

    func item(_ id: String) throws -> WorkItem { try #require(library.item(id)) }

    /// An import replaces the item's notes.
    mutating func importNotes() throws {
        var item = try item(replaced)
        item.notes = "imported"
        try library.update(item)
    }
}

@Suite struct DraftsOfImportedItemsAreDropped {
    @Test func onlyTheirs() throws {
        var desk = try Desk()
        desk.drafts.discard([desk.replaced])
        #expect(try desk.drafts.draft(for: desk.item(desk.replaced)) == NotesDraft(saved: "saved"))
        #expect(try desk.drafts.draft(for: desk.item(desk.other)).typed == "typing")
    }

    /// The open editor still has the old typing. What it asks for is the imported notes, so it saves nothing over them.
    @Test func theOpenEditorDoesNotWriteTheOldTypingBack() throws {
        var desk = try Desk()
        let open = try desk.drafts.draft(for: desk.item(desk.replaced))
        let seen = desk.drafts.discards(of: desk.replaced)
        try desk.importNotes()
        desk.drafts.discard([desk.replaced])

        var draft = desk.drafts.current(open, for: desk.replaced, seen: seen, saved: "imported")
        var saves = 0
        draft.commit(to: desk.replaced) { _ in saves += 1; return true }

        #expect(draft == NotesDraft(saved: "imported"))
        #expect(saves == 0)
    }

    /// The editor may take the imported notes in before it hears of the drop, which keeps the typing. Still dropped.
    @Test func alsoAfterTheNotesWereTakenIn() throws {
        var desk = try Desk()
        var open = try desk.drafts.draft(for: desk.item(desk.replaced))
        let seen = desk.drafts.discards(of: desk.replaced)
        desk.drafts.discard([desk.replaced])
        open.takeIn("imported")
        #expect(open.isUnsaved)
        #expect(desk.drafts.current(open, for: desk.replaced, seen: seen, saved: "imported") == NotesDraft(saved: "imported"))
    }

    @Test func typingAfterTheImportIsKept() throws {
        var desk = try Desk()
        desk.drafts.discard([desk.replaced])
        let seen = desk.drafts.discards(of: desk.replaced)
        var draft = NotesDraft(saved: "imported")
        draft.typed = "imported and more"
        #expect(desk.drafts.current(draft, for: desk.replaced, seen: seen, saved: "imported") == draft)
    }

    /// The same file imported twice drops twice.
    @Test func eachImportCounts() throws {
        var desk = try Desk()
        desk.drafts.discard([desk.replaced])
        desk.drafts.discard([desk.replaced])
        #expect(desk.drafts.discards(of: desk.replaced) == 2)
        #expect(desk.drafts.discards(of: desk.other) == 0)
    }

    @Test func aSavedDraftIsNotHeld() throws {
        var desk = try Desk()
        desk.drafts.hold(NotesDraft(saved: "saved"), for: desk.other)
        #expect(try desk.drafts.draft(for: desk.item(desk.other)) == NotesDraft(saved: "saved"))
    }
}

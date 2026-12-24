import Foundation
import Testing

/// Wave 4 test engineer: parts of the import and clean-up promises that live in the app's views and model, which no
/// test target can run. They are read as text here, so that a later edit that undoes one fails a test. Like the
/// network check of the north star, these are guards on how the source is written, not tests of how it behaves.

private let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func source(_ path: String) throws -> String {
    try String(contentsOf: root.appending(path: path), encoding: .utf8)
}

/// The text from the line that holds `start` to just before the next line that starts a function at the same depth.
private func body(of start: String, in text: String) throws -> String {
    let from = try #require(text.range(of: start), "\(start) is not in the source")
    let rest = text[from.lowerBound...]
    let end = rest.dropFirst(start.count).range(of: "\n    func ") ?? rest.dropFirst(start.count).range(of: "\n    private func ")
    return String(end.map { rest[..<$0.lowerBound] } ?? rest)
}

@Suite struct TheImportQuestionIsAskedBeforeAnythingIsWritten {
    /// AC-1: choosing a file only decodes it.
    @Test func choosingAFileDoesNotImportOrWrite() throws {
        let choosing = try body(of: "func importFile(", in: try source("Sources/OpenBoard/AppModel.swift"))
        #expect(choosing.contains("ImportPreview("))
        for forbidden in ["store.importing", "read(export", "store.edit", "edit(\"", "NotesDrafts.discard", "store.save"] {
            #expect(!choosing.contains(forbidden), "choosing a file must not call \(forbidden)")
        }
        // Nothing but a file with nothing to ask about goes straight to the import.
        #expect(choosing.contains("if pending.preview.needsConfirmation"))
    }

    /// AC-7: drafts are dropped only after a saved import, and a refused or failed one drops none.
    @Test func draftsAreDroppedOnlyAfterASavedImport() throws {
        let importing = try body(of: "func confirmImport(", in: try source("Sources/OpenBoard/AppModel.swift"))
        let drops = importing.components(separatedBy: "NotesDrafts.discard").count - 1
        #expect(drops == 1)
        let saved = try #require(importing.range(of: "else if let incoming"))
        let drop = try #require(importing.range(of: "NotesDrafts.discard"))
        #expect(drop.lowerBound > saved.lowerBound, "the drop must sit inside the branch of a saved import")
        // Only the items the file brought, not every held draft.
        #expect(importing.contains("incoming.items.map(\\.id)"))
        // The stale-board answer asks again and drops nothing.
        let stale = try #require(importing.range(of: "if isOutOfDate"))
        #expect(stale.lowerBound < saved.lowerBound)
    }

    /// The one import path: nothing else in the apps merges a file.
    @Test func onlyOneCallerImports() throws {
        for folder in ["Sources/OpenBoard", "Sources/openboard-mcp"] {
            let files = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: folder).path)
            for name in files where name.hasSuffix(".swift") {
                let text = try source("\(folder)/\(name)")
                if name != "AppModel.swift" {
                    #expect(!text.contains(".importing("), "\(name) imports a file")
                    #expect(!text.contains("read(export"), "\(name) reads an exported file")
                }
            }
        }
        #expect(try source("Sources/OpenBoard/AppModel.swift").components(separatedBy: ".importing(").count - 1 == 1)
    }
}

@Suite struct TheImportDialog {
    private func dialog() throws -> String {
        let text = try source("Sources/OpenBoard/RootView.swift")
        let from = try #require(text.range(of: ".confirmationDialog(importTitle"))
        let to = try #require(text.range(of: ".confirmationDialog(deleteTitle"))
        return String(text[from.lowerBound..<to.lowerBound])
    }

    /// Cancel is the default button and Import is not.
    @Test func cancelIsTheDefault() throws {
        let dialog = try dialog()
        let cancel = try #require(dialog.range(of: "Button(\"Cancel\", role: .cancel)"))
        let defaulted = try #require(dialog.range(of: ".keyboardShortcut(.defaultAction)"))
        #expect(defaulted.lowerBound > cancel.lowerBound)
        #expect(dialog.components(separatedBy: ".keyboardShortcut(.defaultAction)").count - 1 == 1)
        let importButton = try #require(dialog.range(of: "Button(\"Import\""))
        #expect(importButton.lowerBound < cancel.lowerBound)
        let importLine = dialog[importButton.lowerBound...].prefix { $0 != "\n" }
        #expect(!importLine.contains("defaultAction"))
    }

    /// Names in the question are text, never Markdown and never a key to translate.
    @Test func theMessageIsVerbatim() throws {
        let dialog = try dialog()
        #expect(dialog.contains("Text(verbatim:"))
        #expect(dialog.contains("preview.message"))
    }
}

@Suite struct TheImageCleanupHoldsTheLockOnce {
    private func cleanup() throws -> String {
        let text = try source("Sources/BoardKit/Attachments.swift")
        let from = try #require(text.range(of: "public func removeUnusedImages()"))
        let to = try #require(text.range(of: "// MARK: Import and export"))
        return String(text[from.lowerBound..<to.lowerBound])
    }

    /// AC-6: `edit` takes the same lock, and a second hold in one process waits on itself.
    @Test func itNeverCallsEdit() throws {
        let cleanup = try cleanup()
        #expect(!cleanup.contains("edit("), "the clean-up calls edit, which would wait on its own lock")
        #expect(cleanup.components(separatedBy: "locked {").count - 1 == 1)
    }

    /// Reading, the backups and the deleting are all inside the one hold.
    @Test func readingAndDeletingAreInsideIt() throws {
        let text = try cleanup()
        let hold = try #require(text.range(of: "try? locked { removeImagesNothingNeeds() }"))
        let work = try #require(text.range(of: "private func removeImagesNothingNeeds()"))
        #expect(hold.lowerBound < work.lowerBound)
        let inside = String(text[work.lowerBound...])
        for needed in ["contentsOf: file", "contentsOfDirectory(at: backups", "removeItem(at: file)"] {
            #expect(inside.contains(needed))
        }
        // The only caller of the second is the first.
        #expect(text.components(separatedBy: "removeImagesNothingNeeds()").count - 1 == 2)
    }
}

@Suite struct NoToolWritesAroundTheActingWrapper {
    /// North star measure 1: a test must fail if any tool writes without going through `acting`. The tools write only
    /// through `Tools.write`, and that is the one place that opens a store edit.
    @Test func theServerHasOneWayToWrite() throws {
        let tools = try source("Sources/openboard-mcp/Tools.swift")
        let edits = tools.components(separatedBy: "store.edit").count - 1
        let acting = tools.components(separatedBy: ".acting(as:").count - 1
        #expect(edits == 1, "the server edits the board in \(edits) places")
        #expect(acting >= 1)
        for name in ["Server.swift", "main.swift", "ShownImage.swift"] {
            #expect(!(try source("Sources/openboard-mcp/\(name)")).contains("store.edit"), "\(name) writes to the board")
        }
        // The name lookups the tools use are in BoardKit, and only look things up.
        #expect(!(try source("Sources/BoardKit/Names.swift")).contains("store.edit"), "Names.swift writes to the board")
    }
}

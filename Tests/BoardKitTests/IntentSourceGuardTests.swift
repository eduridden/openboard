import Foundation
import Testing
@testable import BoardKit

// Source guards for the App Intents work (AC-17, AC-18, rule S5). They read source text only.
// They hold both when Sources/OpenBoard/Intents/ is absent and when it is full.

private let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let intentStoreFile = "IntentStore.swift"

private func swiftFiles(under relative: String) -> [URL] {
    let folder = root.appending(path: relative)
    guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return [] }
    return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.sorted { $0.path < $1.path }
}

private func relativePath(_ url: URL) -> String {
    String(url.path.dropFirst(root.path.count + 1))
}

/// Source with comments removed, so a word in a comment never trips or hides a guard.
private func strippingComments(_ text: String) -> String {
    var out = ""
    var index = text.startIndex
    while index < text.endIndex {
        let rest = text[index...]
        if rest.hasPrefix("//") {
            while index < text.endIndex, text[index] != "\n" { index = text.index(after: index) }
        } else if rest.hasPrefix("/*") {
            var depth = 0
            while index < text.endIndex {
                let here = text[index...]
                if here.hasPrefix("/*") { depth += 1; index = text.index(index, offsetBy: 2) }
                else if here.hasPrefix("*/") {
                    depth -= 1; index = text.index(index, offsetBy: 2)
                    if depth == 0 { break }
                } else { index = text.index(after: index) }
            }
        } else {
            out.append(text[index]); index = text.index(after: index)
        }
    }
    return out
}

private func code(_ url: URL) throws -> String {
    strippingComments(try String(contentsOf: url, encoding: .utf8))
}

/// Words banned from every intent file.
private let bannedInIntents = [".edit(", ".edit {", ".edit{", ".edit (", "Library(", "FileManager", "URLSession", "Network",
                               "AppShortcutsProvider", "AppEntity", "IndexedEntity"]
/// Words banned from intent files and BoardActions alike: logging and donation (rule S5).
private let bannedLoggingAndDonation = ["print(", "NSLog", "os_log", "Logger(", "import OSLog", "debugPrint(", "dump(",
                                        ".donate(", "donate("]
private let bannedInBoardActions = ["delete", "Delete", "removeItem", "FileManager", "URLSession", "Network"]

private func intentViolations(_ text: String, file: String) -> [String] {
    var found = bannedInIntents.filter { text.contains($0) }
    if file != intentStoreFile, text.contains("Store.standard") { found.append("Store.standard") }
    // A store built by hand would skip the sample app's check.
    if file != intentStoreFile, text.contains("Store(") { found.append("Store(") }
    found += bannedLoggingAndDonation.filter { text.contains($0) }
    if file != intentStoreFile, let range = text.range(of: "func perform(") {
        if !text[range.upperBound...].contains("BoardActions.") { found.append("perform without BoardActions") }
    }
    return found
}

private func boardActionsViolations(_ text: String) -> [String] {
    var found = bannedInBoardActions.filter { text.contains($0) }
    found += bannedLoggingAndDonation.filter { text.contains($0) }
    if unpairedEdits(text) > 0 { found.append("edit without acting(as:)") }
    return found
}

/// How many `.edit` calls (with or without a space before the bracket) are not followed by `acting(as: name)`, the
/// actor BoardActions is recorded under, before the next `.edit`. Each edit needs its own, so one paired edit can't
/// cover another, and `acting(as:)` with some other name does not count.
private func unpairedEdits(_ text: String) -> Int {
    let edit = try! NSRegularExpression(pattern: #"\.edit\s*[({]"#)
    let pairing = try! NSRegularExpression(pattern: #"acting\(as:\s*name\s*\)"#)
    let whole = NSRange(text.startIndex..., in: text)
    let starts = edit.matches(in: text, range: whole).map(\.range.location)
    return starts.enumerated().filter { number, start in
        let end = number + 1 < starts.count ? starts[number + 1] : whole.length
        return pairing.firstMatch(in: text, range: NSRange(location: start, length: end - start)) == nil
    }.count
}

@Suite("Intent source guards")
struct IntentSourceGuardTests {
    @Test func intentFilesObeyTheRules() throws {
        for file in swiftFiles(under: "Sources/OpenBoard/Intents") {
            let name = file.lastPathComponent
            #expect(intentViolations(try code(file), file: name) == [], "\(relativePath(file)) breaks the intent source rules")
        }
    }

    @Test func storeStandardIsReadOnlyInIntentStore() throws {
        let readers = try swiftFiles(under: "Sources/OpenBoard/Intents")
            .filter { try code($0).contains("Store.standard") }.map(\.lastPathComponent)
        #expect(readers.allSatisfy { $0 == intentStoreFile }, "Store.standard read outside IntentStore.swift: \(readers)")
    }

    @Test func boardActionsWritesGoThroughActingAndNeverDelete() throws {
        let file = root.appending(path: "Sources/BoardKit/BoardActions.swift")
        #expect(FileManager.default.fileExists(atPath: file.path), "BoardActions.swift is missing")
        #expect(boardActionsViolations(try code(file)) == [])
    }

    // The guard must not be empty: it has to catch each kind of break on sample text.
    @Test func guardCatchesBreaks() {
        #expect(intentViolations("store.edit(known: s) { _ in }", file: "X.swift").contains(".edit("))
        #expect(intentViolations("store.edit { _ in }", file: "X.swift").contains(".edit {"))
        #expect(intentViolations("let l = Library(projects: [])", file: "X.swift").contains("Library("))
        #expect(intentViolations("FileManager.default", file: "X.swift").contains("FileManager"))
        #expect(intentViolations("URLSession.shared", file: "X.swift").contains("URLSession"))
        #expect(intentViolations("import Network", file: "X.swift").contains("Network"))
        #expect(intentViolations("let s = Store.standard", file: "X.swift").contains("Store.standard"))
        #expect(intentViolations("let s = Store.standard", file: intentStoreFile).isEmpty)
        #expect(intentViolations("struct S: AppShortcutsProvider {}", file: "X.swift").contains("AppShortcutsProvider"))
        #expect(intentViolations("struct E: AppEntity {}", file: "X.swift").contains("AppEntity"))
        #expect(intentViolations("struct E: IndexedEntity {}", file: "X.swift").contains("IndexedEntity"))
        #expect(intentViolations("print(title)", file: "X.swift").contains("print("))
        #expect(intentViolations("try await intent.donate()", file: "X.swift").contains(".donate("))
        #expect(intentViolations("func perform() async throws { let x = 1 }", file: "X.swift")
            .contains("perform without BoardActions"))
        #expect(intentViolations("func perform() async throws { BoardActions.itemsInProgress() }", file: "X.swift").isEmpty)
        #expect(intentViolations("// FileManager in a comment", file: "X.swift").contains("FileManager"))
        #expect(intentViolations(strippingComments("// FileManager in a comment\n/* URLSession /* nested */ */ let a = 1"), file: "X.swift").isEmpty)
        #expect(boardActionsViolations("func removeAll() { delete(item) }").contains("delete"))
        #expect(boardActionsViolations("store.edit { $0 }").contains("edit without acting(as:)"))
        #expect(boardActionsViolations("store.edit { lib in lib.acting(as: name) { } }").isEmpty)
        #expect(boardActionsViolations("print(x)").contains("print("))
    }

    // Each edit needs its own acting(as:): a second, paired edit must not hide an unpaired one, in either order.
    @Test func guardCatchesAnUnpairedEdit() {
        let paired = "store.edit { l in try l.acting(as: name) { $0 } }"
        let unpaired = "store.edit { l in l.setArchived([], true) }"
        #expect(boardActionsViolations(paired + "\n" + unpaired).contains("edit without acting(as:)"))
        #expect(boardActionsViolations(unpaired + "\n" + paired).contains("edit without acting(as:)"))
        #expect(boardActionsViolations(paired + "\n" + paired).isEmpty)
        #expect(boardActionsViolations("store.edit(known: s) { try $0.acting(as: name) { $0 } }").isEmpty)
        #expect(boardActionsViolations("let a = 1").isEmpty)
    }

    // An edit written without a space before the bracket, or paired with another actor's name, is still caught.
    @Test func guardCatchesEditsWithoutASpaceOrWithAnotherName() {
        let flagged = "edit without acting(as:)"
        #expect(boardActionsViolations("store.edit{ l in l.setArchived([], true) }").contains(flagged))
        #expect(boardActionsViolations("store.edit { l in l.setArchived([], true) }").contains(flagged))
        #expect(boardActionsViolations("store.edit (known: s) { l in l.setArchived([], true) }").contains(flagged))
        #expect(boardActionsViolations("store.edit{ l in try l.acting(as: name) { $0 } }").isEmpty)
        #expect(boardActionsViolations("store.edit { l in try l.acting(as: \"Claude\") { $0 } }").contains(flagged))
        #expect(boardActionsViolations("store.edit { l in try l.acting(as: other) { $0 } }").contains(flagged))
        #expect(boardActionsViolations("store.edit { l in try l.acting(as: name) { $0 } }\nstore.edit{ l in try l.acting(as: user) { $0 } }")
            .contains(flagged))
        #expect(intentViolations("store.edit{ _ in }", file: "X.swift").contains(".edit{"))
        #expect(intentViolations("store.edit (known: s) { _ in }", file: "X.swift").contains(".edit ("))
    }

    // Every intent file must exist (a missing one used to pass) and carry the exact title and @Parameter titles.
    @Test func intentTitlesAreExact() throws {
        let expected: [String: (title: String, parameters: [String])] = [
            "AddItemIntent.swift": ("Add Item", ["Project", "Title", "Lane", "Notes"]),
            "MoveItemIntent.swift": ("Move Item", ["Item", "Lane"]),
            "ArchiveItemIntent.swift": ("Archive Item", ["Item"]),
        ]
        for (fileName, want) in expected.sorted(by: { $0.key < $1.key }) {
            let file = root.appending(path: "Sources/OpenBoard/Intents/\(fileName)")
            #expect(FileManager.default.fileExists(atPath: file.path), "\(fileName) is missing")
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            let text = try code(file)
            #expect(text.contains(": AppIntent {"), "\(fileName) must declare AppIntent on the type's line")
            #expect(text.contains("static let title: LocalizedStringResource = \"\(want.title)\""), "\(fileName) has the wrong title")
            let found = text.components(separatedBy: "@Parameter(title: \"").dropFirst()
                .compactMap { $0.components(separatedBy: "\"").first }
            #expect(found == want.parameters, "\(fileName) @Parameter titles are \(found), expected \(want.parameters)")
        }
    }

    // Rule S1: how the sample guard is wired. Without these, deleting a call or changing the id leaves every test green.
    @Test func theSampleGuardIsWired() throws {
        let script = try String(contentsOf: root.appending(path: "build.sh"), encoding: .utf8)
        #expect(script.contains("sample_id=\(SampleGuard.sampleBundleID)\n"), "build.sh and SampleGuard disagree on the id")
        let intentStore = try code(root.appending(path: "Sources/OpenBoard/Intents/\(intentStoreFile)"))
        let check = try #require(intentStore.range(of: "SampleGuard.check("))
        let read = try #require(intentStore.range(of: "Store.standard"))
        #expect(check.lowerBound < read.lowerBound, "IntentStore reads the store before the sample check")
        let model = try code(root.appending(path: "Sources/OpenBoard/AppModel.swift"))
        let initStart = try #require(model.range(of: "init() {"))
        let first = model[initStart.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(first.hasPrefix("Self.refuseUnsafeSample()"), "AppModel.init must check the sample app first")
    }

    // AC-18: no outside dependency, and a network API only in sync code.
    @Test func packageHasNoOutsideDependency() throws {
        let text = strippingComments(try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8))
        #expect(!text.contains(".package("), "Package.swift declares a dependency")
        #expect(!text.contains("url:"), "Package.swift names an outside URL")
        #expect(!text.contains("path: \"../"), "Package.swift names a package outside the repository")
    }

    @Test func noNetworkAPIOutsideSyncCode() throws {
        let words = ["URLSession", "import Network", "NWConnection", "NWPathMonitor", "URLRequest", "CFNetwork", "WebSocket",
                     "import CloudKit", "CKContainer", "CKDatabase"]
        for folder in ["Sources/BoardKit", "Sources/OpenBoard", "Sources/openboard-mcp"] {
            for file in swiftFiles(under: folder) {
                let relative = relativePath(file)
                // Sync code is a folder named Sync, or a file whose name starts with Sync. "Async" is not.
                if relative.split(separator: "/").contains(where: { $0.hasPrefix("Sync") }) { continue }
                let text = try code(file)
                for word in words {
                    #expect(!text.contains(word), "\(relative) uses a network API: \(word)")
                }
            }
        }
    }
}

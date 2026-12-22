import Foundation
import Testing
@testable import BoardKit

// Tests for the findings of the wave 2 review.

@Suite struct LongNames {
    @Test func eachNameIsCutSoWhatWasDoneStaysInTheSentence() throws {
        var site = try Site()
        let long = String(repeating: "x", count: 500)
        try site.rename(to: long)
        try site.rename(to: "Short")
        let summary = site.library.boardHistory[1].summary
        #expect(summary == "Renamed lane “\(String(repeating: "x", count: 80))…” to “Short”")
    }

    @Test func whatCannotBeSeenDoesNotUseUpTheCut() throws {
        var site = try Site()
        try site.rename(to: "a" + String(repeating: "\u{200B}", count: 200) + "end")
        #expect(site.library.boardHistory[0].summary.contains("“a end”"))
    }

    @Test func colorsAndDescriptionsAreCutToo() throws {
        var site = try Site()
        var tag = site.tag, module = site.module
        let long = String(repeating: "y", count: 500)
        try site.library.acting(as: "claude-code") { library in
            (tag.color, module.description) = (long, String(repeating: "\u{200B}", count: 100) + "words")
            try library.update(tag)
            try library.update(module)
        }
        #expect(!site.library.boardHistory[0].summary.contains(String(repeating: "y", count: 81)))
        #expect(site.library.boardHistory[1].summary.contains("“words”"))
    }
}

@Suite struct NamesThatDrawBlank {
    @Test(arguments: ["\u{200B}", "\u{2800}", "\u{301}", "\u{E000}", "\u{3164}", "...", " The\u{200B} User "])
    func oneIsStoredAndReadAsUnnamed(_ name: String) throws {
        #expect(Library.recordedName(name) == Library.unnamedAgent)
        var site = try Site()
        try site.rename(as: name)
        #expect(site.library.boardHistory[0].actor == Library.unnamedAgent)
        #expect(site.library.history.last?.actor != name)
        // From a file too.
        site.library.boardHistory[0].actor = name
        let loaded = try Library(data: site.library.data())
        #expect(loaded.boardHistory[0].actor == Library.unnamedAgent)
    }

    @Test(arguments: ["claude-code", "7", "Ünï", "👩 2"])
    func aUsableNameIsKeptAsItIs(_ name: String) {
        #expect(Library.recordedName(name) == name)
    }
}

@Suite struct Pins {
    @Test func puttingBackACreatedModuleLeavesAnotherProjectsPins() throws {
        var site = try Site()
        let id = site.project.id
        try site.library.acting(as: "claude-code") { try $0.addModule(to: id, name: "Next") }
        let created = site.library.modules[1].id
        let other = try site.library.addProject(name: "Other")
        let theirs = Pin(id: newID(), projectID: other.id, kind: "module", itemID: created, sortOrder: 0)
        site.library.pins = [Pin(id: newID(), projectID: id, kind: "module", itemID: created, sortOrder: 0), theirs]
        try site.library.putBack(site.library.boardHistory[0])
        #expect(site.library.pins == [theirs])
    }
}

@Suite struct ForgedLines {
    @Test func aNameWithLineBreaksStaysOnItsOwnLine() {
        let message = Store.leftOutMessage(["OB-1 shot\nand 5 more\u{2028}The file was saved.", "OB-2 b"])
        let lines = message.components(separatedBy: .newlines)
        #expect(lines.count == 4)
        #expect(lines[1] == "OB-1 shot and 5 more The file was saved.")
    }

    @Test func aLongNameIsCut() {
        let lines = Store.leftOutMessage(["OB-1 " + String(repeating: "z", count: 500)]).components(separatedBy: .newlines)
        #expect(lines[1] == "OB-1 " + String(repeating: "z", count: 75) + "…")
    }
}

@Suite struct Order {
    @Test func theRecordsShowByTimeNewestFirst() throws {
        var site = try Site()
        try site.rename(to: "One")
        let real = site.library.boardHistory[0]
        // As an import leaves them: an older one appended at the end, and two made at the same moment.
        let times: [(String, Int64)] = [("first", 20), ("second", 30), ("third", 30), ("imported", 10), ("odd", .min)]
        site.library.boardHistory = times.map { name, at in
                var record = real
                (record.id, record.actor, record.at) = (name, name, at)
                return record
            }
        #expect(site.library.newestBoardChanges.map(\.actor) == ["third", "second", "first", "imported", "odd"])
    }
}

@Suite struct WhatAPutBackWouldChange {
    @Test func itCountsWhatTheRealPutBackThenChanges() throws {
        var site = try Site()
        let todo = site.lane(.todo), doing = site.lane(.doing)
        let claimed = try site.library.add(WorkItem(projectID: site.project.id, laneID: doing.id, title: "claimed")).id
        let moved = try site.library.add(WorkItem(projectID: site.project.id, laneID: todo.id, title: "moved")).id
        try site.library.claim(claimed, by: "codex")
        // The lane stops counting as In Progress and then as Done, which ends the claim.
        try site.library.acting(as: "claude-code") { library in
            try library.updateLane(doing.id, name: doing.name, status: .done)
            try library.updateLane(todo.id, name: todo.name, status: .doing)
        }
        // One has been moved since, so it keeps its place.
        site.library.move([moved], toLane: site.lane(.backlog).id, before: nil)
        let record = site.library.boardHistory[0]

        let effect = site.library.putBackEffect(record)
        let before = site.library
        try site.library.putBack(record)
        let changed = site.library.items.filter { $0 != before.item($0.id) }
        #expect(effect == PutBackEffect(items: changed.count,
                                        claims: changed.filter { $0.agent != before.item($0.id)?.agent }.count))
        #expect(effect == PutBackEffect(items: 1, claims: 1))
    }

    @Test func aRecordThatWouldBeRefusedHasNone() throws {
        var site = try Site()
        try site.rename(to: "One")
        try site.rename(to: "Two")
        let before = site.library
        #expect(site.library.putBackEffect(site.library.boardHistory[0]) == nil)
        #expect(site.library.putBackEffect(site.library.boardHistory[1]) == PutBackEffect(items: 0, claims: 0))
        #expect(site.library == before)
    }
}

// MARK: - Gaps in the put back tests

@Suite struct WhatPuttingBackLeavesAlone {
    private func titles(_ library: Library, in laneID: String) -> [String] {
        library.items(inLane: laneID).map(\.title)
    }

    @Test func aReorderTheUserMadeSinceIsKept() throws {
        var site = try Site()
        let id = site.project.id, todo = site.lane(.todo)
        let first = try site.library.add(WorkItem(projectID: id, laneID: todo.id, title: "first")).id
        _ = try site.library.add(WorkItem(projectID: id, laneID: todo.id, title: "second"))
        // Only what the lane counts as changes, so the items stay in it.
        try site.library.acting(as: "claude-code") { try $0.updateLane(todo.id, name: todo.name, status: .doing) }
        site.library.move([first], toLane: todo.id, before: nil)
        #expect(titles(site.library, in: todo.id) == ["second", "first"])
        try site.library.putBack(site.library.boardHistory[0])
        #expect(titles(site.library, in: todo.id) == ["second", "first"])
    }

    @Test func itemsFromALaneThatGoesKeepTheOrderTheyHadThere() throws {
        var site = try Site()
        let id = site.project.id
        try site.library.acting(as: "claude-code") { try $0.addLane(to: id, name: "Review", status: .doing) }
        let review = try #require(site.library.lanes(in: id).first { $0.name == "Review" })
        _ = try site.library.add(WorkItem(projectID: id, laneID: review.id, title: "added first"))
        _ = try site.library.add(WorkItem(projectID: id, laneID: review.id, title: "added on top"), at: .top)
        let neighbour = try #require(site.library.lanes(in: id).prefix { $0.id != review.id }.last)
        #expect(neighbour.status != .done)
        try site.library.putBack(site.library.boardHistory[0])
        #expect(titles(site.library, in: neighbour.id).suffix(2) == ["added on top", "added first"])
    }

    @Test func anIDThatAnotherProjectUsesIsRefusedAsNotThisProjects() throws {
        var site = try Site()
        let other = try site.library.addProject(name: "Other")
        let tag = site.tag, module = site.module
        site.library.acting(as: "claude-code") { $0.deleteTag(tag.id); $0.deleteModule(module.id) }
        site.library.tags.append(BoardKit.Tag(id: tag.id, projectID: other.id, name: "Theirs", color: "red", sortOrder: 0))
        site.library.modules.append(Module(id: module.id, projectID: other.id, name: "Theirs", sortOrder: 0))
        #expect(site.library.boardHistory.count == 2)
        for record in site.library.boardHistory {
            #expect {
                try site.library.putBack(record)
            } throws: {
                $0.localizedDescription.contains("doesn't match this project")
            }
        }
    }
}

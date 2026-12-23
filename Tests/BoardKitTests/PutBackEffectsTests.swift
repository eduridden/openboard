import Foundation
import Testing
@testable import BoardKit

/// The sample fixture with agent changes on top: labels and modules made and renamed, and lanes renamed. Some can still
/// be put back and some are refused. The newest makes a lane with a claimed item count as Done, so putting it back
/// changes items and a claim. `extraItems` makes the board larger.
private func sampleBoard(records: Int, extraItems: Int = 0) throws -> Library {
    let url = try #require(Bundle.module.url(forResource: "sample-data", withExtension: "json", subdirectory: "Fixtures"))
    var library = try Library(data: Data(contentsOf: url))
    let projects = library.activeProjects.map(\.id)
    for index in 0..<extraItems {
        let project = projects[index % projects.count], lanes = library.lanes(in: project)
        _ = try library.add(WorkItem(projectID: project, laneID: lanes[index % lanes.count].id, title: "Sample \(index)"))
    }
    var step = 0
    while library.boardHistory.count < records - 1 {
        let project = projects[step % projects.count]
        try library.acting(as: "sample-agent") { library in
            switch (step / projects.count) % 5 {
            case 0: _ = try library.addTag(to: project, name: "Label \(step)", color: "red")
            case 1: _ = try library.addModule(to: project, name: "Module \(step)")
            case 2, 4:
                let lanes = library.lanes(in: project), lane = lanes[step % lanes.count]
                try library.updateLane(lane.id, name: "Lane \(step)", status: lane.status)
            default:
                var tag = library.tags(in: project)[0]
                tag.name = "Renamed \(step)"
                try library.update(tag)
            }
        }
        step += 1
    }
    let project = projects[0]
    let doing = try #require(library.lanes(in: project).first { $0.status == .doing })
    let claimed = try library.add(WorkItem(projectID: project, laneID: doing.id, title: "Sample claimed item")).id
    try library.claim(claimed, by: "sample-agent")
    try library.acting(as: "sample-agent") { try $0.updateLane(doing.id, name: doing.name, status: .done) }
    return library
}

private func milliseconds(_ work: () throws -> Void) rethrows -> Double {
    let duration = try ContinuousClock().measure(work)
    return Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000
}

private let environment = ProcessInfo.processInfo.environment

@Suite struct PutBackEffectsMemo {
    @Test func aThousandRecordsReadTwiceAreWorkedOutOnceEach() async throws {
        let library = try sampleBoard(records: 1000)
        let effects = PutBackEffects()
        var allowed = 0, refused = 0, altering = 0
        for record in library.boardHistory {
            let answer = await effects.effect(of: record, in: library)
            #expect(answer == library.putBackEffect(record))
            if let answer {
                allowed += 1
                if answer.items > 0, answer.claims > 0 { altering += 1 }
            } else {
                refused += 1
            }
        }
        // All kinds are in the sample: a refusal has to be remembered too, and counts that aren't nothing told apart.
        #expect(allowed > 0 && refused > 0 && altering > 0)
        for record in library.boardHistory { _ = await effects.effect(of: record, in: library) }
        #expect(await effects.workedOut == 1000)
    }

    @Test func oneEditMakesTheNextReadWorkItOutAgain() async throws {
        var library = try sampleBoard(records: 5)
        let record = library.boardHistory[0]
        let effects = PutBackEffects()
        let before = await effects.effect(of: record, in: library)
        #expect(before == PutBackEffect(items: 0, claims: 0))
        // An equal board that was read separately is the same board.
        _ = await effects.effect(of: record, in: try Library(data: library.data()))
        _ = await effects.effect(of: record, in: library)
        #expect(await effects.workedOut == 1)

        // The edit changes no record, only what putting this one back would do: an item now carries the new label.
        let label = try #require(library.tags.first { $0.name.hasPrefix("Label ") })
        var item = try #require(library.items.first { $0.projectID == label.projectID })
        item.tagIDs.append(label.id)
        try library.update(item)
        let after = await effects.effect(of: record, in: library)
        #expect(after == nil)
        #expect(after == library.putBackEffect(record))
        #expect(await effects.workedOut == 2)
    }

    /// An imported record's id is not to be trusted, so two that share one are still worked out apart.
    @Test func recordsThatShareAnIDAreToldApart() async throws {
        var library = try sampleBoard(records: 5)
        var other = library.boardHistory[1]
        other.id = library.boardHistory[0].id
        library.boardHistory[1] = other
        let effects = PutBackEffects()
        for record in library.boardHistory {
            #expect(await effects.effect(of: record, in: library) == library.putBackEffect(record))
        }
        #expect(await effects.workedOut == 5)
    }

    @Test func aReadThatWasCancelledIsNotWorkedOutOrRemembered() async throws {
        let library = try sampleBoard(records: 5)
        let effects = PutBackEffects()
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await effects.effect(of: library.boardHistory[0], in: library)
        }
        #expect(await cancelled.value == nil)
        #expect(await effects.workedOut == 0)
        #expect(await effects.effect(of: library.boardHistory[0], in: library) == PutBackEffect(items: 0, claims: 0))
    }
}

@Suite struct PutBackEffectsSample {
    /// Writes the 1,000-record board for the hand check into an empty temporary folder that `OPENBOARD_SAMPLE_BOARD` names.
    @Test(.enabled(if: environment["OPENBOARD_SAMPLE_BOARD"] != nil))
    func writeTheSampleBoard() throws {
        let folder = URL(filePath: try #require(environment["OPENBOARD_SAMPLE_BOARD"]), directoryHint: .isDirectory)
        let store = Store(folder: folder)
        // Never over a board that is there.
        try #require(!FileManager.default.fileExists(atPath: store.file.path))
        let board = try sampleBoard(records: 1000, extraItems: 1000)
        _ = try store.edit { $0 = board }
        let newest = board.newestBoardChanges[0]
        print("TOP ROW \(newest.summary) / \(String(describing: board.putBackEffect(newest)))")
    }
}

@Suite struct PutBackEffectsMeasure {
    /// Prints what the Agent Changes window works out on 1,000 records. It asserts no time.
    @Test(.enabled(if: environment["OPENBOARD_MEASURE"] != nil), arguments: [0, 1000])
    func thousandRecords(extraItems: Int) throws {
        let library = try sampleBoard(records: 1000, extraItems: extraItems)
        let records = library.newestBoardChanges
        var effects = 0, allowed = 0.0, refused = 0.0, worst = 0.0
        for record in records {
            var effect: PutBackEffect?
            let time = milliseconds { effect = library.putBackEffect(record) }
            if effect == nil { refused += time } else { allowed += time; effects += 1 }
            worst = max(worst, time)
        }
        var sorted = 0, characters = 0
        let sorting = milliseconds { for _ in 0..<10 { sorted += library.newestBoardChanges.count } } / 10
        let summaries = milliseconds { for record in records { characters += record.summary.count } }
        var shared = library
        let decoded = try Library(data: library.data())
        shared.actor = ""
        var equal = false
        let sharedCompare = milliseconds { for _ in 0..<1000 { equal = shared == library } } / 1000
        let other = try Library(data: library.data())
        let decodedCompare = milliseconds { for _ in 0..<10 { equal = decoded == other } } / 10
        #expect(equal && sorted > 0 && characters > 0)
        print("""
        MEASURE items=\(library.items.count) history=\(library.history.count) records=\(records.count)
          put-back: \(effects) allowed in \(allowed) ms, \(records.count - effects) refused in \(refused) ms, \
        total \(allowed + refused) ms, worst one \(worst) ms
          newestBoardChanges \(sorting) ms per call; 1000 summaries \(summaries) ms
          library ==: shared storage \(sharedCompare) ms, separately decoded \(decodedCompare) ms
        """)
    }
}

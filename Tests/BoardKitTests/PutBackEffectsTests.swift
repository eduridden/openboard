import Foundation
import Testing
@testable import BoardKit

/// The sample fixture with agent changes on top: labels and modules made and renamed, lanes renamed and, now and then,
/// counted differently. Some can still be put back and some are refused. `extraItems` makes the board larger.
private func sampleBoard(records: Int, extraItems: Int = 0) throws -> Library {
    let url = try #require(Bundle.module.url(forResource: "sample-data", withExtension: "json", subdirectory: "Fixtures"))
    var library = try Library(data: Data(contentsOf: url))
    let projects = library.activeProjects.map(\.id)
    for index in 0..<extraItems {
        let project = projects[index % projects.count], lanes = library.lanes(in: project)
        _ = try library.add(WorkItem(projectID: project, laneID: lanes[index % lanes.count].id, title: "Sample \(index)"))
    }
    var step = 0
    while library.boardHistory.count < records {
        let project = projects[step % projects.count]
        try library.acting(as: "sample-agent") { library in
            switch (step / projects.count) % 5 {
            case 0: _ = try library.addTag(to: project, name: "Label \(step)", color: "red")
            case 1: _ = try library.addModule(to: project, name: "Module \(step)")
            case 2, 4:
                let lanes = library.lanes(in: project), lane = lanes[step % lanes.count]
                let status: Status = step % 100 < projects.count
                    ? (lane.status == .doing ? .todo : .doing) : lane.status
                try library.updateLane(lane.id, name: "Lane \(step)", status: status)
            default:
                var tag = library.tags(in: project)[0]
                tag.name = "Renamed \(step)"
                try library.update(tag)
            }
        }
        step += 1
    }
    return library
}

private func milliseconds(_ work: () throws -> Void) rethrows -> Double {
    let duration = try ContinuousClock().measure(work)
    return Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000
}

private let environment = ProcessInfo.processInfo.environment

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

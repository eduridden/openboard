import BoardKit
import SwiftUI

/// The Agent Changes window's name, in the app's scenes and its Window menu.
enum AgentChangesWindow {
    static let title = "Agent Changes"
    static let id = "agent-changes"
}

/// Set while the Agent Changes window is the active scene, to grey the menus. The SDK's `@Entry` needs Xcode.
private struct AgentChangesInFrontKey: FocusedValueKey {
    typealias Value = Bool
}

extension FocusedValues {
    var agentChangesInFront: Bool? {
        get { self[AgentChangesInFrontKey.self] }
        set { self[AgentChangesInFrontKey.self] = newValue }
    }
}

/// Every change an agent made to a project, its lanes, labels or modules, newest first, each with a way back.
/// A record can come from an imported file, so all of its text is drawn as plain text.
struct BoardHistoryView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var pendingDelete: PendingDelete?
    @ViewState private var refusal: String?
    @ViewState private var effects = PutBackEffects()

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 320)
            .focusedSceneValue(\.agentChangesInFront, true)
            .confirmsDelete($pendingDelete)
            .alert("Can't Put Back", item: $refusal) { _ in
                Button("OK") {}
            } message: { reason in
                Text(verbatim: reason)
            }
    }

    @ViewBuilder private var content: some View {
        // After a failed read the model still holds the old board, so this is asked first.
        if model.loadFailure != nil {
            ContentUnavailableView("Can't Open Your Data", systemImage: "externaldrive.badge.exclamationmark",
                                   description: Text("The main window says why."))
        } else if model.library.boardHistory.isEmpty {
            ContentUnavailableView("No Agent Changes", systemImage: "clock.arrow.circlepath",
                                   description: Text("Changes that agents make to projects, lanes, labels and modules show here."))
        } else {
            // Rows go by position, because an imported record's id is not to be trusted.
            let records = model.library.newestBoardChanges
            List(records.indices, id: \.self) { index in
                row(records[index])
            }
        }
    }

    private func row(_ record: BoardChange) -> some View {
        let summary = Self.start(record.summary, 1000)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: projectName(record))
                    .font(.headline)
                    .lineLimit(2)
                Text(verbatim: summary)
                    .lineLimit(6)
                    .help(Text(verbatim: summary))
                PutBackLine(effects: effects, asked: .init(record: record, library: model.library))
                HStack(spacing: 12) {
                    Text(date(record), format: .dateTime.day().month().year().hour().minute())
                    Text(verbatim: "by \(actor(record))")
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Put back") { ask(record) }
        }
        .padding(.vertical, 4)
    }

    // MARK: Text

    private static func start(_ text: String, _ length: Int) -> String {
        let cut = text.prefix(length)
        return cut.endIndex == text.endIndex ? text : "\(cut)…"
    }

    private func projectName(_ record: BoardChange) -> String {
        let name = BoardChange.shown(model.library.project(record.projectID)?.name ?? "")
        return name.isEmpty ? "(no visible name)" : Self.start(name, 200)
    }

    /// The name as it is drawn must not be blank or pass for the user's, once what can't be seen is taken out.
    private func actor(_ record: BoardChange) -> String {
        Self.start(BoardChange.shown(Library.recordedName(record.actor)), 100)
    }

    /// A time from a file can be any number, so it is kept to years a date can be written in.
    private func date(_ record: BoardChange) -> Date {
        Date(timeIntervalSince1970: Double(min(max(record.at, 0), 253_402_000_000_000)) / 1000)
    }

    // MARK: Putting back

    /// Asks first when putting the record back removes something, like every other delete.
    private func ask(_ record: BoardChange) {
        let removes = record.removes
        guard !removes.isEmpty else { return putBack(record) }
        let what = switch record.content {
        case .project: "project"
        case .lanes: "lane"
        case .labels: "label"
        case .modules: "module"
        }
        var names = removes.prefix(3).map { "“\(Self.start($0, 60))”" }.joined(separator: ", ")
        if removes.count > 3 { names += " and \(removes.count - 3) more" }
        let title = "Put back and remove the \(what)\(removes.count == 1 ? "" : "s") \(names)?"
        $pendingDelete.ask(title) { putBack(record) }
    }

    /// Saves the one way everything else does. A refusal is shown here, and taken from the model so that the main
    /// window doesn't show it too.
    private func putBack(_ record: BoardChange) {
        guard !model.edit("Put Back", { try $0.putBack(record) }) else { return }
        refusal = model.errorMessage
        model.errorMessage = nil
    }
}

/// What putting one record back would change, asked for when its row appears and again when the board changes.
private struct PutBackLine: View {
    struct Asked: Equatable {
        var record: BoardChange
        var library: Library
    }

    let effects: PutBackEffects
    let asked: Asked
    @ViewState private var answer: (record: BoardChange, effect: PutBackEffect?)?

    var body: some View {
        // The task hangs on the stack, which holds a view even while there is nothing to say.
        VStack(alignment: .leading, spacing: 0) {
            // Rows go by position, so an answer is shown only for the record it was worked out for. A record that
            // can't go back now has no count; pressing its button says why.
            if let answer, answer.record == asked.record, let effect = answer.effect {
                Text(verbatim: "Put back would change \(Self.count(effect.items, "item")) and "
                    + Self.count(effect.claims, "claim"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task(id: asked) {
            let effect = await effects.effect(of: asked.record, in: asked.library)
            if !Task.isCancelled { answer = (asked.record, effect) }
        }
    }

    private static func count(_ number: Int, _ word: String) -> String { "\(number) \(word)\(number == 1 ? "" : "s")" }
}

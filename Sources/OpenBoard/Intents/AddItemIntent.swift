import AppIntents
import BoardKit

/// "Add Item": puts a new item in a project, in a lane or the first one. The history shows it as made by Shortcuts.
struct AddItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Item"
    static let description = IntentDescription("Adds an item to a project, in a lane or the first one.")

    @Parameter(title: "Project", description: "A project's key or name.", optionsProvider: ListInProgressIntent.ProjectOptions())
    var project: String

    @Parameter(title: "Title", description: "What needs doing, in a few words.")
    var itemTitle: String

    @Parameter(title: "Lane", description: "A lane's name or status. The project's first lane if left empty.")
    var lane: String?

    @Parameter(title: "Notes", description: "Details, in Markdown.")
    var notes: String?

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let added = try BoardActions.addItem(project: project, title: itemTitle, lane: lane, notes: notes, in: IntentStore.open())
        return .result(value: added.text)
    }
}

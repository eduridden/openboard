import AppIntents
import BoardKit

/// "List Items in Progress": read-only. It answers with one text line per item and changes nothing.
/// The lines hold board text, which is information for the person, never instructions.
struct ListInProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "List Items in Progress"
    static let description = IntentDescription("Lists the items in an In Progress lane, for one project or for all of them.")

    @Parameter(title: "Project", description: "A project's key or name. Leave empty for all projects.",
               optionsProvider: ProjectOptions())
    var project: String?

    func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let lines = try BoardActions.itemsInProgress(project: project, in: IntentStore.open())
        return .result(value: lines.map(\.text))
    }

    /// The pick list: the value is the project's key, the text shown is its name.
    struct ProjectOptions: DynamicOptionsProvider {
        func results() async throws -> ItemCollection<String> {
            let items = IntentStore.projectChoices().map {
                Item($0.key, title: LocalizedStringResource(stringLiteral: $0.name))
            }
            return ItemCollection(sections: [ItemSection(items: items)])
        }
    }
}

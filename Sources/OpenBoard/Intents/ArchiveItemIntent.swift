import AppIntents
import BoardKit

/// "Archive Item": takes an item off the board and keeps it. Nothing is deleted.
struct ArchiveItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Archive Item"
    static let description = IntentDescription("Archives an item, by its reference like WEB-12. Nothing is deleted.")

    @Parameter(title: "Item", description: "The item's reference, like WEB-12.")
    var item: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let result = try BoardActions.archiveItem(item, in: IntentStore.open())
        let text = result.item.text
        return .result(value: result.wasArchived ? "Already archived, nothing changed: \(text)" : "Archived, not deleted: \(text)")
    }
}

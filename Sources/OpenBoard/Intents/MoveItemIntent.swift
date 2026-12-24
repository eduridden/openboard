import AppIntents
import BoardKit

/// "Move Item": moves an item to the top of a lane. An archived item or an unknown lane is refused in plain words.
struct MoveItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Move Item"
    static let description = IntentDescription("Moves an item to the top of a lane, by the item's reference like WEB-12.")

    @Parameter(title: "Item", description: "The item's reference, like WEB-12.")
    var item: String

    @Parameter(title: "Lane", description: "A lane's name or status.")
    var lane: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let moved = try BoardActions.moveItem(item, toLane: lane, in: IntentStore.open())
        return .result(value: moved.text)
    }
}

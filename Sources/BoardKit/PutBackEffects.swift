/// What putting each record back would alter, for the Agent Changes window. Each one is found by doing it to a copy of
/// the board, so it is worked out only when asked for, off the main actor, and remembered until the board differs.
/// This is only what a row says: putting a record back asks the board itself.
public actor PutBackEffects {
    private var library = Library()
    /// By the whole record, because an imported one's id is not to be trusted. A refused one is kept as `nil`.
    private var known: [BoardChange: PutBackEffect?] = [:]
    /// How many times one has been worked out. Tests read it.
    private(set) var workedOut = 0

    public init() {}

    /// `library.putBackEffect(record)`, or `nil` with nothing done when the asking task has been cancelled.
    public func effect(of record: BoardChange, in library: Library) -> PutBackEffect? {
        // A row that has scrolled away must not keep the ones on screen waiting.
        guard !Task.isCancelled else { return nil }
        if library != self.library { known = [:] }
        // Kept even when equal: comparing two that share their storage costs next to nothing.
        self.library = library
        if let answer = known[record] { return answer }
        workedOut += 1
        let answer = library.putBackEffect(record)
        known.updateValue(answer, forKey: record)
        return answer
    }
}

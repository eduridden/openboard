import AppIntents
import BoardKit
import Foundation

// A refusal thrown by an action is shown in its own words. Without this the system shows only a general failure.
nonisolated extension BoardError: CustomLocalizedStringResourceConvertible {
    public var localizedStringResource: LocalizedStringResource { "\(errorDescription ?? localizedDescription)" }
}

/// The one place an action reads the board's store. Every action asks here, so the sample app's safety check
/// (rule S1) runs before anything is read, and a source guard can look for `Store.standard` in this file only.
nonisolated enum IntentStore {
    /// The store to use, or a refusal in plain words if this is the sample app and its data folder is unsafe.
    static func open() throws -> Store {
        let verdict = SampleGuard.check(bundleID: Bundle.main.bundleIdentifier,
                                        dataFolder: ProcessInfo.processInfo.environment["OPENBOARD_DATA"],
                                        realFolder: SampleGuard.realFolder)
        if case .refused(let message) = verdict { throw BoardError(message) }
        return Store.standard
    }

    /// The active projects, for a pick list: the key is the value, the name is what is shown. A board that
    /// can't be read gives an empty list, and the action itself then says why when it runs.
    static func projectChoices() -> [(key: String, name: String)] {
        guard let store = try? open(), let library = try? store.load().library else { return [] }
        return library.activeProjects.map { ($0.key, $0.name) }
    }
}

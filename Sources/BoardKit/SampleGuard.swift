import Foundation

/// Rule S1: the sample app fails closed. Without a data folder of its own it must never open the real board.
/// This is a pure function, so the app's start-up and the later intent store can ask the same question.
public enum SampleGuard {
    /// The bundle id of the sample app.
    public static let sampleBundleID = "local.openboard.native.sample"

    public enum Verdict: Equatable, Sendable {
        case allowed
        case refused(String)

        public var isAllowed: Bool { self == .allowed }
    }

    /// Decides whether an app with this bundle id may read the board.
    /// - Parameters:
    ///   - bundleID: the running app's bundle id. Any other id than the sample's is allowed.
    ///   - dataFolder: the value of `OPENBOARD_DATA`, or nil if unset.
    ///   - realFolder: the real board's data folder.
    ///   - currentDirectory: what a relative `dataFolder` is resolved against.
    public static func check(bundleID: String?, dataFolder: String?, realFolder: URL,
                             currentDirectory: URL = URL(filePath: FileManager.default.currentDirectoryPath,
                                                         directoryHint: .isDirectory)) -> Verdict {
        guard bundleID == sampleBundleID else { return .allowed }
        guard let dataFolder, !dataFolder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .refused("The sample app has no data folder of its own, so it will not open. Build it again with ./build.sh --sample.")
        }
        let folder = URL(filePath: dataFolder, directoryHint: .isDirectory, relativeTo: currentDirectory)
        let chosen = key(for: folder)
        let real = key(for: realFolder)
        // A link inside the sample folder could lead to the real board's files, which start-up clean-up would then touch.
        let linksToReal = ["Library.json", "Images", "Backups"].contains { key(for: folder.appending(path: $0)).starts(with: real) }
        if chosen.starts(with: real) || real.starts(with: chosen) || linksToReal {
            return .refused("The sample app's data folder is the real board's folder, or inside it or around it, so it will not open. Build it again with ./build.sh --sample.")
        }
        return .allowed
    }

    /// The real board's default folder, as `Store.standard` picks it when `OPENBOARD_DATA` is unset.
    public static var realFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "OpenBoard Native", directoryHint: .isDirectory)
    }

    /// The path as comparable parts: symlinks resolved as far as the path exists, then the rest added, with letter
    /// case and Unicode form folded. Folding case also refuses on a case-sensitive disk, which is the safe side.
    static func key(for url: URL) -> [String] {
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.path != "/" {
            rest.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent()
        }
        let resolved = existing.resolvingSymlinksInPath()
        let parts = resolved.pathComponents + rest
        return parts.filter { $0 != "/" && $0 != "." && !$0.isEmpty }
            .map { $0.precomposedStringWithCanonicalMapping.lowercased() }
    }
}

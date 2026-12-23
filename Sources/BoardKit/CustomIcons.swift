import Foundation

/// The user's own project icons: SVG files in an `Icons` folder beside the board. The app draws them in one color.
///
/// A project keeps `custom:` and the file's name without `.svg`. That text can come from an imported file, so it is
/// only ever compared with the names in the folder, and never made into a path.
public enum CustomIcon {
    private static let prefix = "custom:"

    public static func isCustom(_ icon: String) -> Bool { icon.hasPrefix(prefix) }

    public static func icon(for file: URL) -> String { prefix + name(of: file) }

    public static func name(of file: URL) -> String { file.deletingPathExtension().lastPathComponent }

    /// What a stored icon is called.
    public static func name(ofIcon icon: String) -> String { isCustom(icon) ? String(icon.dropFirst(prefix.count)) : icon }
}

extension Store {
    public var icons: URL { folder.appending(path: "Icons", directoryHint: .isDirectory) }

    /// The SVG files in the icons folder, by name. None when there is no folder or it can't be read: an icon is only
    /// decoration, so a project then shows the plain folder.
    public func customIcons() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: icons, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return files.filter { $0.pathExtension.lowercased() == "svg" }
            .sorted { CustomIcon.name(of: $0).localizedStandardCompare(CustomIcon.name(of: $1)) == .orderedAscending }
    }

    /// The files by the text a project keeps, so a stored icon is looked up and never made into a path.
    public func customIconFiles() -> [String: URL] {
        Dictionary(customIcons().map { (CustomIcon.icon(for: $0), $0) }) { first, _ in first }
    }
}

import Foundation

/// A web address kept on an item. In the file it is one of OpenBoard's `evidence` links, so both apps read it.
public struct WebLink: Identifiable, Hashable, Sendable {
    public var id: String
    public var url: URL
    /// What to show for it; empty shows the address.
    public var title: String
    public var createdAt: Int64

    /// Takes an address as people paste it: `example.com/page` gets `https://`.
    /// Only web and mail addresses, because a click opens whatever is here, and agents can add them too.
    public init(_ address: String, title: String = "") throws {
        let address = address.trimmed
        let hasScheme = address.contains("://") || address.lowercased().hasPrefix("mailto:")
        guard !address.contains(where: \.isWhitespace), let url = URL(string: hasScheme ? address : "https://" + address),
              Self.isAllowed(url)
        else { throw BoardError("\(address.isEmpty ? "That" : address) isn't a web address.") }
        (id, self.url, self.title, createdAt) = (newID(), url, title.trimmed, now())
    }

    public static func isAllowed(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "http", "https": url.host()?.isEmpty == false
        case "mailto": url.absoluteString.contains("@")
        default: false
        }
    }

    /// The title, or the address without the parts that say nothing.
    public var name: String {
        if !title.isEmpty { return title }
        var text = url.absoluteString
        for start in ["https://", "http://", "mailto:", "www."] where text.hasPrefix(start) { text.removeFirst(start.count) }
        return text.hasSuffix("/") ? String(text.dropLast()) : text
    }

    /// Reads a link from the file. Nil for the other kinds, and for evidence that is a file path.
    init?(stored: JSONValue) {
        guard stored["kind"] == "evidence", let id: String = stored["id"], let address: String = stored["target_ref"],
              let url = URL(string: address), Self.isAllowed(url) else { return nil }
        (self.id, self.url, title) = (id, url, stored["title"] ?? "")
        if case .int(let time)? = stored["created_at"] as JSONValue? { createdAt = time } else { createdAt = 0 }
    }

    func stored(on itemID: String) -> JSONValue {
        ["id": .string(id), "source_item": .string(itemID), "kind": "evidence", "target_item": .null,
         "target_ref": .string(url.absoluteString), "title": .string(title), "created_at": .int(createdAt)]
    }
}

/// An image on an item. The picture itself is a file in the store's `Images` folder, which never changes once written.
public struct Picture: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var format: Format
    public var createdAt: Int64

    public enum Format: String, Codable, Sendable {
        case png, jpeg, gif, webp, heic, tiff

        /// Goes by the content, not by what the file is called.
        public init?(_ data: Data) {
            let head = [UInt8](data.prefix(12))
            func has(_ text: String, at start: Int = 0) -> Bool { head.dropFirst(start).starts(with: Array(text.utf8)) }
            if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { self = .png }
            else if head.starts(with: [0xFF, 0xD8, 0xFF]) { self = .jpeg }
            else if has("GIF8") { self = .gif }
            else if has("RIFF"), has("WEBP", at: 8) { self = .webp }
            else if has("ftyp", at: 4), ["heic", "heix", "mif1", "hevc", "heim"].contains(where: { has($0, at: 8) }) { self = .heic }
            else if head.starts(with: [0x49, 0x49, 0x2A, 0]) || head.starts(with: [0x4D, 0x4D, 0, 0x2A]) { self = .tiff }
            else { return nil }
        }

        public var mimeType: String { "image/\(rawValue)" }
    }

    enum CodingKeys: String, CodingKey { case id, name, format, createdAt = "created_at" }

    var fileName: String { "\(id).\(format.rawValue)" }
    /// The id is part of a file name, so one from outside has to look like ours.
    var isSafe: Bool { UUID(uuidString: id) != nil }
}

extension Store {
    public static let largestImage = 25_000_000

    var images: URL { folder.appending(path: "Images") }

    public func file(of picture: Picture) -> URL { images.appending(path: picture.fileName) }

    /// Saves an image's file. It shows once the picture is added to an item.
    public func save(image data: Data, name: String) throws -> Picture {
        let name = name.trimmed.isEmpty ? "Image" : name.trimmed
        guard let format = Picture.Format(data) else {
            throw BoardError("\(name) isn't an image OpenBoard can keep. Use PNG, JPEG, GIF, WebP, HEIC or TIFF.")
        }
        guard data.count <= Self.largestImage else { throw BoardError("\(name) is larger than 25 MB.") }
        let picture = Picture(id: newID(), name: name, format: format, createdAt: now())
        try write(data, for: picture)
        return picture
    }

    private func write(_ data: Data, for picture: Picture) throws {
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        try writeImage(data, file(of: picture))
    }

    /// Deletes files of images that no item has any more. Ones a backup still has are kept, and so are ones from the last
    /// day, which an agent may be adding right now. The reading and the deleting happen in one hold of the lock, so no
    /// save lands between them. It never calls `edit`, which would wait on that same lock.
    public func removeUnusedImages() {
        // Taking the lock makes its file, so a folder with no board is left as it was.
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try? locked { removeImagesNothingNeeds() }
    }

    private func removeImagesNothingNeeds() {
        let files = FileManager.default
        guard let library = try? Data(contentsOf: file),
              let copies = try? files.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil),
              let found = try? files.contentsOfDirectory(at: images, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let old = found.filter {
            guard let date = try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return false }
            return date < Date.now.addingTimeInterval(-86_400)
        }
        var unused = Dictionary(grouping: old, by: { $0.deletingPathExtension().lastPathComponent })
            .filter { UUID(uuidString: $0.key) != nil }
        guard !unused.isEmpty else { return }
        Self.strikeOut(&unused, namedIn: library)
        for copy in copies where copy.pathExtension == "json" {
            // If a backup can't be read, there is no telling what it needs.
            guard let data = try? Data(contentsOf: copy) else { return }
            Self.strikeOut(&unused, namedIn: data)
        }
        for file in unused.values.joined() { try? files.removeItem(at: file) }
    }

    /// Takes out of `ids` every one written anywhere in `data`. It reads the data once, however many ids there are:
    /// searching for each in turn held the lock for many seconds.
    private static func strikeOut(_ ids: inout [String: [URL]], namedIn data: Data) {
        let dash = UInt8(ascii: "-")
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            // An id is 36 characters, with dashes at these four places.
            guard bytes.count >= 36 else { return }
            for start in 0...(bytes.count - 36) where bytes[start + 8] == dash && bytes[start + 13] == dash
                && bytes[start + 18] == dash && bytes[start + 23] == dash {
                ids[String(decoding: bytes[start..<start + 36], as: UTF8.self)] = nil
            }
        }
    }

    // MARK: Import and export

    private struct ImageFiles: Codable { var image_files: [String: Data]? }

    /// Whether import takes this as the picture's file.
    private static func accepts(_ data: Data, for picture: Picture) -> Bool {
        Picture.Format(data) == picture.format && data.count <= largestImage
    }

    /// All of the library, or one project, as a file for another Mac. The images are inside it.
    /// `leftOut` is called for each image that isn't, because its file can't be read or import would refuse it.
    public func export(
        _ library: Library, only projectID: String? = nil, leftOut: (WorkItem, Picture) -> Void = { _, _ in }
    ) throws -> Data {
        var files: [String: Data] = [:]
        for item in library.items where projectID == nil || item.projectID == projectID {
            for picture in item.images {
                if let data = try? Data(contentsOf: file(of: picture)), Self.accepts(data, for: picture) {
                    files[picture.id] = data
                } else {
                    leftOut(item, picture)
                }
            }
        }
        return try library.data(only: projectID, version: BoardFile.exported, images: files)
    }

    /// What to say about the images an export left out, each given as its item's reference and its name.
    public static func leftOutMessage(_ images: [String]) -> String {
        let count = images.count
        var lines = [count == 1 ? "1 image is missing from the export:" : "\(count) images are missing from the export:"]
        // A name from a file could hold line breaks and write lines of its own.
        lines += images.prefix(10).map(BoardChange.cut)
        if count > 10 { lines.append("and \(count - 10) more") }
        lines.append("The file was saved without \(count == 1 ? "it" : "them").")
        return lines.joined(separator: "\n")
    }

    /// Merges an exported file into the board. `save` runs the change inside one locked edit and returns whether it was
    /// saved. The file is read inside it, so nothing is written for a board that doesn't load. Returns what the file
    /// held, or `nil` when it wasn't saved, and then the image files this import made are removed: on a new board they
    /// would be taken for what is left of a lost one. `shown` is what the user was asked about: if the board has changed
    /// since, the change throws `ImportPreview.Changed` before anything is written.
    public func importing(
        _ data: Data, shown: ImportPreview, save: (_ change: (inout Library) throws -> Void) -> Bool
    ) -> Library? {
        var incoming = Library(), made: [URL] = []
        let isSaved = save { library in
            try shown.check(library, importing: data)
            incoming = try read(export: data, made: &made)
            library.merge(incoming)
        }
        if !isSaved { made.forEach { try? FileManager.default.removeItem(at: $0) } }
        return isSaved ? incoming : nil
    }

    /// Reads an exported file and saves the images in it. Pictures whose file is missing are left out.
    public func read(export data: Data) throws -> Library {
        var made: [URL] = []
        return try read(export: data, made: &made)
    }

    /// `made` gets each image file this call creates, also when it throws part of the way through.
    private func read(export data: Data, made: inout [URL]) throws -> Library {
        var library = try Library(data: data)
        let files = try JSONDecoder().decode(ImageFiles.self, from: data).image_files ?? [:]
        for index in library.items.indices {
            library.items[index].images = try library.items[index].images.filter { picture in
                if FileManager.default.fileExists(atPath: file(of: picture).path) { return true }
                guard let data = files[picture.id], Self.accepts(data, for: picture) else { return false }
                try write(data, for: picture)
                made.append(file(of: picture))
                return true
            }
        }
        return library
    }
}

import BoardKit
import ImageIO
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// The item's web links. Clicking one opens it in the browser.
struct LinksSection: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model
    @ViewState private var address = ""
    @ViewState private var renaming: WebLink?
    @ViewState private var title = ""
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        Section("Links") {
            ForEach(item.links) { link in
                HStack {
                    Link(destination: link.url) {
                        Label(link.name, systemImage: link.url.scheme == "mailto" ? "envelope" : "link").lineLimit(1)
                    }
                    .help(link.url.absoluteString)
                    Spacer()
                    Menu("Link options", systemImage: "ellipsis") { actions(link) }
                        .labelStyle(.iconOnly)
                        .menuStyle(.button)
                        .menuIndicator(.hidden)
                        .buttonStyle(.borderless)
                        .fixedSize()
                }
                .contextMenu { actions(link) }
            }
            TextField("Add link", text: $address, prompt: Text("Paste a link and press Return"))
                .labelsHidden()
                .onSubmit {
                    if !address.trimmed.isEmpty, model.addLink(address, to: item.id) { address = "" }
                }
        }
        .confirmsDelete($pendingDelete)
        .alert("Rename Link", item: $renaming) { link in
            TextField("Name", text: $title)
            Button("Rename") {
                model.update(item.id, "Rename Link") { item in
                    if let index = item.links.firstIndex(where: { $0.id == link.id }) { item.links[index].title = title.trimmed }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Leave it empty to show the address.")
        }
    }

    @ViewBuilder private func actions(_ link: WebLink) -> some View {
        Button("Copy Link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(link.url.absoluteString, forType: .string)
        }
        Button("Rename…") {
            title = link.title
            renaming = link
        }
        Divider()
        Button("Remove", role: .destructive) {
            $pendingDelete.ask("Delete the link “\(link.name)”?") {
                model.update(item.id, "Remove Link") { $0.links.removeAll { $0.id == link.id } }
            }
        }
    }
}

/// The item's images. Click one for Quick Look; add more by dropping, pasting, or choosing files.
struct ImagesSection: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model
    @ViewState private var preview: URL?
    @ViewState private var isChoosing = false
    @ViewState private var isTargeted = false
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        Section("Images") {
            VStack(alignment: .leading, spacing: 10) {
                if item.images.isEmpty {
                    Text("Drop images here")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(item.images) { picture in
                            Button { preview = model.store.file(of: picture) } label: {
                                Thumbnail(picture: picture, side: 200)
                                    .frame(height: 84)
                                    .clipShape(.rect(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .help(picture.name)
                            .accessibilityLabel(picture.name)
                            .contextMenu { actions(picture) }
                        }
                    }
                }
                HStack {
                    Button("Choose…") { isChoosing = true }
                    PasteButton(payloadType: DroppedImage.self) { images in model.addImages(images, to: item.id) }
                }
            }
            .confirmsDelete($pendingDelete)
            .padding(4)
            .background(.tint.opacity(isTargeted ? 0.15 : 0), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .dropDestination(for: DroppedImage.self) { images, _ in
                model.addImages(images, to: item.id)
                return !images.isEmpty
            } isTargeted: {
                isTargeted = $0
            }
        }
        .quickLookPreview($preview, in: item.images.map(model.store.file(of:)))
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            do {
                let images = try result.get().map { try DroppedImage(data: Data(contentsOf: $0), name: $0.lastPathComponent) }
                if !images.isEmpty { model.addImages(images, to: item.id) }
            } catch {
                model.errorMessage = error.localizedDescription
            }
        }
    }

    @ViewBuilder private func actions(_ picture: BoardKit.Picture) -> some View {
        let file = model.store.file(of: picture)
        Button("Quick Look") { preview = file }
        Button("Copy Image") {
            guard let image = NSImage(contentsOf: file) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        Divider()
        Button("Remove", role: .destructive) {
            $pendingDelete.ask("Delete the image “\(picture.name)”?") {
                model.update(item.id, "Remove Image") { $0.images.removeAll { $0.id == picture.id } }
            }
        }
    }
}

/// An image as it arrives from another app or the clipboard.
nonisolated struct DroppedImage: Transferable, Sendable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            DroppedImage(data: try Data(contentsOf: received.file), name: received.file.lastPathComponent)
        }
        DataRepresentation(importedContentType: .image) { DroppedImage(data: $0, name: "") }
    }
}

/// A picture scaled to fill its frame. Only a small version is read into memory.
struct Thumbnail: View {
    let picture: BoardKit.Picture
    /// The longest side to load, in pixels.
    let side: Int
    @Environment(AppModel.self) private var model
    @ViewState private var image: NSImage?

    var body: some View {
        // The overlay keeps a wide picture from asking for more room than the frame has.
        Color.secondary.opacity(0.12)
            .overlay {
                if let image { Image(nsImage: image).resizable().scaledToFill() }
            }
            .clipped()
            .task(id: picture.id) { image = await ThumbnailCache.image(model.store.file(of: picture), side: side) }
    }
}

private enum ThumbnailCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func image(_ file: URL, side: Int) async -> NSImage? {
        // An image's file never changes, so its name is enough.
        let key = "\(file.lastPathComponent) \(side)" as NSString
        if let known = cache.object(forKey: key) { return known }
        guard let image = await load(file, side: side) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    @concurrent private nonisolated static func load(_ file: URL, side: Int) async -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Twice the size, for Retina and for filling a frame of another shape.
            kCGImageSourceThumbnailMaxPixelSize: side * 2,
        ]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

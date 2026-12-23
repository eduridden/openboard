import AppKit
import BoardKit
import SwiftUI

/// An SF Symbol, an emoji, or one of the user's own icons. All but emoji take the foreground color.
struct IconView: View {
    let icon: String
    var size: CGFloat = 16

    var body: some View {
        if CustomIcon.isCustom(icon) {
            if let image = CustomIconImages.image(for: icon) {
                // A font doesn't size a picture, so this is the box a symbol of that size fills.
                Image(nsImage: image).resizable().scaledToFit().frame(width: size * 1.15, height: size * 1.15)
                    .accessibilityLabel(CustomIcon.name(ofIcon: icon))
            } else {
                symbol("folder")
            }
        } else if icon.unicodeScalars.contains(where: { !$0.isASCII }) {
            Text(icon).font(.system(size: size))
        } else {
            symbol(icon.isEmpty ? "folder" : icon)
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: size, weight: .medium))
    }
}

/// The pictures for the user's own icons, read once. The icon picker reads them again each time it opens.
enum CustomIconImages {
    private static var cache: [String: NSImage]?

    static func image(for icon: String) -> NSImage? {
        (cache ?? reload())[icon]
    }

    @discardableResult
    static func reload() -> [String: NSImage] {
        var images: [String: NSImage] = [:]
        for file in Store.standard.customIcons() {
            guard let image = NSImage(contentsOf: file), image.isValid else { continue }
            // Only its shape is used, so it takes the color around it.
            image.isTemplate = true
            images[CustomIcon.icon(for: file)] = image
        }
        cache = images
        return images
    }
}

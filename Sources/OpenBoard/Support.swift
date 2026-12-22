import BoardKit
import SwiftUI

/// In the macOS 27 SDK `@State` is a macro whose plugin ships only with Xcode. The alias reaches SwiftUI's
/// property wrapper directly, so the app builds with just the Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

enum Setting {
    static let appearance = "appearance"
    static let backdrop = "backdropStrength"
    static let showsBacklog = "showsBacklog"
    static let doneDays = "doneDays"
    static let asksBeforeDeleting = "asksBeforeDeleting"
    static let defaultDoneDays = 30
}

enum Appearance: String, CaseIterable {
    case system, light, dark

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Color

extension Color {
    init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(.sRGB, red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    var hex: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let parts = [c.redComponent, c.greenComponent, c.blueComponent].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }

    /// The colors labels can have, by the names OpenBoard stores.
    static let tokens = ["red", "orange", "yellow", "green", "teal", "blue", "indigo", "purple", "pink", "gray"]

    init(token: String) {
        self = switch token {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "teal": .teal
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        default: .gray
        }
    }
}

struct Theme: Equatable {
    var colors: [Color]

    static let presets: [[String]] = [
        ["#6E5BF0", "#C45BD8", "#4C8DF6"], ["#3D8BF2", "#5FD3C6"], ["#F2A65A", "#F2D16B", "#E8736B"],
        ["#E86FA8", "#B07CF0"], ["#2FA37C", "#9CCB5A"], ["#4A6FA5", "#8FB8DE"], ["#D9534F", "#F0965A"], ["#6B7280", "#A3ACBA"],
    ]

    init(_ project: Project?) {
        guard let project else {
            colors = [.indigo, .teal, .pink]
            return
        }
        let chosen = project.themeColors.compactMap(Color.init(hex:))
        colors = chosen.isEmpty ? [Color(token: project.color)] : chosen
    }

    /// The first color, dark enough that white text on it reads well.
    var accent: Color {
        guard let c = NSColor(colors[0]).usingColorSpace(.sRGB) else { return colors[0] }
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        func luminance(_ s: CGFloat) -> CGFloat {
            0.2126 * linear(c.redComponent * s) + 0.7152 * linear(c.greenComponent * s) + 0.0722 * linear(c.blueComponent * s)
        }
        var scale: CGFloat = 1
        while luminance(scale) > 0.2 { scale -= 0.04 }
        return Color(.sRGB, red: c.redComponent * scale, green: c.greenComponent * scale, blue: c.blueComponent * scale)
    }
}

// MARK: - Glass and materials

/// What the whole window sits on: the desktop, blurred, with the project's colors washed over it. The system's
/// Liquid Glass (sidebar, toolbar, sheets) picks its color up from here.
struct Backdrop: View {
    let theme: Theme
    @AppStorage(Setting.backdrop) private var strength = 0.5
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            if reduceTransparency {
                Color(nsColor: .windowBackgroundColor)
            } else {
                BehindWindowBlur()
            }
            MeshGradient(
                width: 3, height: 3,
                points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.6, 0.4], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
                colors: [color(0), color(0), color(1), color(1), color(2), color(0), color(2), color(1), color(2)]
            )
            .opacity(strength * (scheme == .dark ? 0.55 : 0.7) * (reduceTransparency ? 0.4 : 1))
        }
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.5), value: theme)
    }

    private func color(_ index: Int) -> Color { theme.colors[index % theme.colors.count] }
}

/// SwiftUI's materials blur what is inside the window; this one blurs what is behind it.
private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Apple's guidance keeps Liquid Glass for controls and navigation, and asks for standard materials in the
/// content below it. Lanes and panels use this: a material with a lit edge.
struct PanelSurface: ViewModifier {
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.18), lineWidth: 1) }
    }
}

/// Cards: a translucent fill, not another blur, so a long board stays quick and text stays easy to read.
struct CardSurface: ViewModifier {
    var radius: CGFloat = 13
    var isSelected = false
    @ViewState private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        let opacity = reduceTransparency || contrast == .increased ? 1 : isHovered ? 0.85 : 0.68
        content
            .background { shape.fill(Color(nsColor: .controlBackgroundColor).opacity(opacity)) }
            .overlay {
                if isSelected {
                    shape.strokeBorder(.tint, lineWidth: 2)
                } else {
                    shape.strokeBorder(contrast == .increased ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white.opacity(0.2)), lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(isHovered ? 0.14 : 0.07), radius: isHovered ? 7 : 3, y: isHovered ? 3 : 1)
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

extension View {
    func panelSurface(radius: CGFloat = 20) -> some View { modifier(PanelSurface(radius: radius)) }
    func cardSurface(radius: CGFloat = 13, isSelected: Bool = false) -> some View {
        modifier(CardSurface(radius: radius, isSelected: isSelected))
    }
}

// MARK: - Symbols

extension Kind {
    var symbol: String {
        switch self {
        case .task: "checkmark.square"
        case .bug: "ladybug"
        case .feature: "sparkles"
        case .improvement: "arrow.up.right.square"
        }
    }

    var color: Color {
        switch self {
        case .task: .blue
        case .bug: .red
        case .feature: .purple
        case .improvement: .green
        }
    }
}

extension Priority {
    var symbol: String {
        switch self {
        case .none: "minus"
        case .urgent: "exclamationmark.square.fill"
        default: "cellularbars"
        }
    }

    /// How much of the signal bars is filled.
    var level: Double {
        switch self {
        case .none: 0
        case .low: 0.34
        case .medium: 0.67
        case .high, .urgent: 1
        }
    }

    var color: Color {
        switch self {
        case .none: .secondary
        case .low: .blue
        case .medium: .yellow
        case .high: .orange
        case .urgent: .red
        }
    }
}

extension Status {
    var symbol: String {
        switch self {
        case .backlog: "circle.dashed"
        case .todo: "circle"
        case .doing: "circle.lefthalf.filled"
        case .done: "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .backlog, .todo: .secondary
        case .doing: .orange
        case .done: .green
        }
    }
}

struct PriorityIcon: View {
    let priority: Priority

    var body: some View {
        Image(systemName: priority.symbol, variableValue: priority.level)
            .foregroundStyle(priority.color)
            .accessibilityLabel("Priority: \(priority.title)")
    }
}

/// An SF Symbol or an emoji.
struct ProjectIcon: View {
    let project: Project
    var size: CGFloat = 16

    var body: some View {
        if project.icon.unicodeScalars.contains(where: { !$0.isASCII }) {
            Text(project.icon).font(.system(size: size))
        } else {
            Image(systemName: project.icon.isEmpty ? "folder" : project.icon).font(.system(size: size, weight: .medium))
        }
    }
}

/// A project's icon on its colors, for tiles and headers.
struct ProjectBadge: View {
    let project: Project
    var size: CGFloat = 32

    var body: some View {
        let theme = Theme(project)
        ProjectIcon(project: project, size: size * 0.5)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(theme.accent.gradient, in: .rect(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}

// MARK: - Dates

extension Day {
    /// "Today", "Tomorrow", a weekday this week, else a short date.
    var short: String {
        let today = Day.today
        if self == today { return "Today" }
        if self == today.adding(days: 1) { return "Tomorrow" }
        if self == today.adding(days: -1) { return "Yesterday" }
        if self > today, self < today.adding(days: 7) { return date.formatted(.dateTime.weekday(.wide)) }
        let sameYear = description.prefix(4) == today.description.prefix(4)
        return date.formatted(sameYear ? .dateTime.day().month(.abbreviated) : .dateTime.day().month(.abbreviated).year())
    }
}

extension Int64 {
    /// A stored time, in milliseconds, as a date.
    var asDate: Date { Date(timeIntervalSince1970: Double(self) / 1000) }
}

// MARK: - Layout

/// Lays views out in rows, wrapping like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (subview, frame) in zip(subviews, rows.frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], width: CGFloat, height: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (frames, widest, y + rowHeight)
    }
}

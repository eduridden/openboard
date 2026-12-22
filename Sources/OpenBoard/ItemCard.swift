import BoardKit
import SwiftUI

struct ItemCard: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model

    var body: some View {
        let isSelected = model.selection.contains(item.id)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: item.kind.symbol)
                    .foregroundStyle(item.kind.color)
                    .accessibilityLabel(item.kind.title)
                Text(model.library.reference(item)).foregroundStyle(.secondary)
                Spacer()
                if model.library.isPinned(item.id) {
                    Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("Pinned")
                }
                if item.priority != .none { PriorityIcon(priority: item.priority) }
            }
            .font(.caption)
            Text(item.title)
                .font(.body.weight(.medium))
                .foregroundStyle(item.status == .done ? .secondary : .primary)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            ItemChips(item: item)
            if let cover = item.images.first {
                Thumbnail(picture: cover, side: 320)
                    .frame(maxWidth: .infinity)
                    .frame(height: 110)
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
        }
        .padding(12)
        .cardSurface(isSelected: isSelected)
        .onTapGesture {
            if NSEvent.modifierFlags.contains(.command) {
                model.selection.formSymmetricDifference([item.id])
            } else {
                model.selection = [item.id]
                model.showsInspector = true
            }
        }
        .contextMenu { ItemMenu(ids: isSelected ? model.selection : [item.id]) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.open(item) }
    }
}

/// The agent working on it, labels, module, due date, and how many links and images it has.
struct ItemChips: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model

    var body: some View {
        let tags = model.library.tags(in: item.projectID).filter { item.tagIDs.contains($0.id) }
        let module = item.moduleID.flatMap(model.library.module)
        if !tags.isEmpty || module != nil || item.due != nil || !item.agent.isEmpty || !item.links.isEmpty || !item.images.isEmpty {
            FlowLayout {
                if !item.agent.isEmpty {
                    Chip(color: .accentColor) { Label(item.agent, systemImage: "sparkles") }
                        .accessibilityLabel("\(item.agent) is working on this")
                }
                ForEach(tags) { TagChip(tag: $0) }
                if let module { Chip { Label(module.name, systemImage: "shippingbox") } }
                if let due = item.due { DueChip(due: due, isDone: item.status == .done) }
                if !item.links.isEmpty {
                    Chip { Label("\(item.links.count)", systemImage: "link") }.accessibilityLabel("Links: \(item.links.count)")
                }
                if !item.images.isEmpty {
                    Chip { Label("\(item.images.count)", systemImage: "photo") }.accessibilityLabel("Images: \(item.images.count)")
                }
            }
        }
    }
}

struct Chip<Content: View>: View {
    var color: Color = .secondary
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.caption)
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.13), in: .capsule)
    }
}

struct TagChip: View {
    let tag: Tag

    var body: some View {
        Chip(color: Color(token: tag.color)) {
            HStack(spacing: 4) {
                Circle().fill(Color(token: tag.color)).frame(width: 6, height: 6)
                Text(tag.name).foregroundStyle(.primary)
            }
        }
    }
}

struct DueChip: View {
    let due: Day
    let isDone: Bool

    var body: some View {
        let isLate = !isDone && due < .today
        Chip(color: isLate ? .red : .secondary) {
            Label(due.short, systemImage: isLate ? "calendar.badge.exclamationmark" : "calendar")
                .foregroundStyle(isLate ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        }
        .accessibilityLabel(isLate ? "Overdue, \(due.short)" : "Due \(due.short)")
    }
}

/// The menu for one or more items, wherever they are shown.
struct ItemMenu: View {
    let ids: Set<String>
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = ids.compactMap(model.library.item)
        if let first = items.first {
            if items.count == 1 { Button("Open") { model.open(first) } }
            if items.allSatisfy({ $0.status != .done }) { Button("Mark as Done") { model.complete(ids) } }
            if Set(items.map(\.projectID)).count == 1 {
                Menu("Move To") {
                    ForEach(model.library.lanes(in: first.projectID)) { lane in
                        Button(lane.name) { model.move(ids, toLane: lane.id) }
                    }
                }
            }
            Menu("Priority") {
                ForEach(Priority.allCases.reversed(), id: \.self) { priority in
                    Button(priority.title) { change("Change Priority") { $0.priority = priority } }
                }
            }
            Menu("Type") {
                ForEach(Kind.allCases, id: \.self) { kind in
                    Button(kind.title) { change("Change Type") { $0.kind = kind } }
                }
            }
            Divider()
            if items.count == 1 {
                Button(model.library.isPinned(first.id) ? "Unpin" : "Pin to Sidebar") {
                    model.edit("Pin") { $0.togglePin(first.id) }
                }
            }
            Button(items.count == 1 ? "Copy Reference" : "Copy References") { model.copyReferences(ids) }
            Divider()
            Button("Archive") { model.archive(ids) }
            Button("Delete…", role: .destructive) { model.requestDelete(ids) }
        }
    }

    private func change(_ name: String, _ change: (inout WorkItem) -> Void) {
        model.edit(name) { library in
            for id in ids {
                guard var item = library.item(id) else { continue }
                change(&item)
                try library.update(item)
            }
        }
    }
}

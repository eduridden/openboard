import BoardKit
import SwiftUI

struct BoardView: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @AppStorage(Setting.showsBacklog) private var showsBacklog = true
    // Read here so the board redraws when the setting changes; `visibleItems` applies it.
    @AppStorage(Setting.doneDays) private var doneDays = Setting.defaultDoneDays

    private static let laneWidth: CGFloat = 288
    private static let spacing: CGFloat = 14

    var body: some View {
        let lanes = model.library.lanes(in: project.id).filter { showsBacklog || $0.status != .backlog }
        let items = Dictionary(grouping: model.visibleItems(in: project), by: \.laneID)
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Self.spacing) {
                ForEach(lanes) { lane in
                    LaneView(lane: lane, items: items[lane.id] ?? [])
                        .frame(width: Self.laneWidth)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            // One container over every lane, so a card can be dragged to any place on the board.
            .reorderContainer(for: WorkItem.self, in: String.self) { difference in
                let before: String? = if case .before(let id) = difference.destination.position { id } else { nil }
                model.edit("Move") {
                    $0.move(difference.sources, toLane: difference.destination.collectionID, before: before)
                }
            }
            .dropConfiguration { session in
                // An empty lane has no card to aim at, so work out which one the pointer is over.
                let index = Int(session.location.x / (Self.laneWidth + Self.spacing))
                guard lanes.indices.contains(index), (items[lanes[index].id] ?? []).isEmpty else {
                    return DropConfiguration(operation: .move)
                }
                return DropConfiguration(
                    operation: .move,
                    destination: ReorderDifference<String, String>.Destination(position: .end, collectionID: lanes[index].id)
                )
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background {
            // A click on empty space deselects.
            Color.clear.contentShape(.rect).onTapGesture { model.selection = [] }
        }
        .onKeyPress(.escape) {
            guard !model.selection.isEmpty else { return .ignored }
            model.selection = []
            return .handled
        }
    }
}

private struct LaneView: View {
    let lane: Lane
    let items: [WorkItem]
    @Environment(AppModel.self) private var model
    @ViewState private var isAdding = false

    var body: some View {
        VStack(spacing: 0) {
            LaneHeader(lane: lane, count: items.count) { isAdding = true }
            ScrollView {
                VStack(spacing: 8) {
                    if isAdding { QuickAddField(lane: lane, isPresented: $isAdding) }
                    LazyVStack(spacing: 8) {
                        ForEach(items) { ItemCard(item: $0) }
                            .reorderable(collectionID: lane.id)
                    }
                    if items.isEmpty && !isAdding {
                        Text(model.filter.isActive || !model.search.isEmpty ? "No matching items" : "Drop items here")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 72)
                    }
                }
                .padding([.horizontal, .bottom], 8)
                .padding(.top, 2)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .panelSurface(radius: 21)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(lane.name), \(items.count) items")
    }
}

private struct LaneHeader: View {
    let lane: Lane
    let count: Int
    let add: () -> Void
    @Environment(AppModel.self) private var model
    @ViewState private var isRenaming = false
    @ViewState private var name = ""
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: lane.status.symbol).foregroundStyle(lane.status.color)
            Text(lane.name).font(.headline).lineLimit(1)
            Text(count, format: .number).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()
            Group {
                Button("Add to \(lane.name)", systemImage: "plus", action: add)
                    .help("Add an item to \(lane.name)")
                Menu("Lane Options", systemImage: "ellipsis") { menu }
                    .menuIndicator(.hidden)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            // The project's color is too dark to read on a lane in dark mode.
            .tint(.secondary)
            .fixedSize()
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 11)
        .contentShape(.rect)
        .contextMenu { menu }
        .confirmsDelete($pendingDelete)
        .alert("Rename Lane", isPresented: $isRenaming) {
            TextField("Name", text: $name)
            Button("Rename") { model.edit("Rename Lane") { try $0.updateLane(lane.id, name: name, status: lane.status) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private var menu: some View {
        let lanes = model.library.lanes(in: lane.projectID)
        let index = lanes.firstIndex { $0.id == lane.id } ?? 0
        Button("Rename…") {
            name = lane.name
            isRenaming = true
        }
        Picker("Counts As", selection: Binding(
            get: { lane.status },
            set: { status in model.edit("Change Lane") { try $0.updateLane(lane.id, name: lane.name, status: status) } }
        )) {
            ForEach(Status.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        Divider()
        Button("Move Left") { model.edit("Move Lane") { $0.moveLane(lane.id, before: lanes[index - 1].id) } }
            .disabled(index == 0)
        Button("Move Right") {
            model.edit("Move Lane") { $0.moveLane(lane.id, before: lanes.indices.contains(index + 2) ? lanes[index + 2].id : nil) }
        }
        .disabled(index >= lanes.count - 1)
        Button("Add Lane") { model.edit("Add Lane") { try $0.addLane(to: lane.projectID, name: "New Lane") } }
        Divider()
        Button("Delete Lane", role: .destructive) {
            $pendingDelete.ask("Delete the lane “\(lane.name)”?") { model.edit("Delete Lane") { try $0.deleteLane(lane.id) } }
        }
            .disabled(lanes.count < 2)
    }
}

/// Stays open after Return, so several items can go in one after another. Escape or an empty Return closes it.
private struct QuickAddField: View {
    let lane: Lane
    @Binding var isPresented: Bool
    @Environment(AppModel.self) private var model
    @ViewState private var title = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("New item", text: $title, axis: .vertical)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .padding(12)
            .cardSurface(isSelected: true)
            .onAppear { isFocused = true }
            .onSubmit {
                guard add() else { return isPresented = false }
                isFocused = true
            }
            .onExitCommand { isPresented = false }
            .onChange(of: isFocused) { _, focused in
                if !focused {
                    add()
                    isPresented = false
                }
            }
    }

    @discardableResult
    private func add() -> Bool {
        guard !title.trimmed.isEmpty else { return false }
        let item = WorkItem(projectID: lane.projectID, laneID: lane.id, title: title)
        title = ""
        return model.edit("Add Item") { try $0.add(item, at: .top) }
    }
}

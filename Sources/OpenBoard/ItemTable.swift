import BoardKit
import SwiftUI

struct ItemTable: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @AppStorage(Setting.doneDays) private var doneDays = Setting.defaultDoneDays
    /// Empty until a column header is clicked: board order.
    @ViewState private var order: [KeyPathComparator<Row>] = []

    struct Row: Identifiable {
        let item: WorkItem
        let lane: String
        let module: String
        var id: String { item.id }
        var number: Int { item.number }
        var title: String { item.title }
        var priority: Int { item.priority.rank }
        /// Items with no due date sort after those with one.
        var due: String { item.due?.description ?? "9999" }
    }

    var body: some View {
        @Bindable var model = model
        Table(rows, selection: $model.selection, sortOrder: $order) {
            TableColumn("ID", value: \.number) { row in
                Label {
                    Text(model.library.reference(row.item)).foregroundStyle(.secondary).monospacedDigit()
                } icon: {
                    Image(systemName: row.item.kind.symbol).foregroundStyle(row.item.kind.color)
                }
            }
            .width(min: 70, ideal: 84, max: 110)
            TableColumn("Title", value: \.title) { row in
                HStack {
                    Text(row.item.title).lineLimit(1)
                    ForEach(model.library.tags(in: project.id).filter { row.item.tagIDs.contains($0.id) }) { TagChip(tag: $0) }
                }
            }
            .width(min: 180, ideal: 380)
            TableColumn("Lane", value: \.lane) { row in
                Label { Text(row.lane) } icon: {
                    Image(systemName: row.item.status.symbol).foregroundStyle(row.item.status.color)
                }
            }
            .width(min: 90, ideal: 120)
            TableColumn("Priority", value: \.priority) { row in
                if row.item.priority != .none {
                    Label { Text(row.item.priority.title) } icon: { PriorityIcon(priority: row.item.priority) }
                }
            }
            .width(min: 80, ideal: 95)
            TableColumn("Module", value: \.module) { Text($0.module).foregroundStyle(.secondary) }
                .width(min: 80, ideal: 110)
            TableColumn("Due", value: \.due) { row in
                if let due = row.item.due { DueChip(due: due, isDone: row.item.status == .done) }
            }
            .width(min: 80, ideal: 100)
        }
        .scrollContentBackground(.hidden)
        // The stripes are opaque and carry on below the last item, over the backdrop.
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { ids in
            ItemMenu(ids: ids)
        } primaryAction: { ids in
            if let item = ids.first.flatMap(model.library.item) { model.open(item) }
        }
        .onDeleteCommand { model.requestDelete(model.selection) }
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView("No Items", systemImage: "tray", description: Text("Nothing here matches yet."))
            }
        }
    }

    private var rows: [Row] {
        let rows = model.visibleItems(in: project).map { item in
            Row(item: item, lane: model.library.lane(item.laneID)?.name ?? "",
                module: item.moduleID.flatMap(model.library.module)?.name ?? "")
        }
        return order.isEmpty ? rows : rows.sorted(using: order)
    }
}

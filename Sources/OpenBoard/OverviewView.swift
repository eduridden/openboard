import BoardKit
import SwiftUI

struct OverviewView: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.library.items(in: project.id)
        let open = items.filter { $0.status != .done }
        let late = open.count { $0.due.map { $0 < .today } ?? false }
        let due = open.filter { $0.due != nil }.sorted { $0.due! < $1.due! }.prefix(6)
        let modules = model.library.modules(in: project.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    ProjectBadge(project: project, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.name).font(.title.bold())
                        if !project.notes.isEmpty { Text(project.notes).foregroundStyle(.secondary) }
                    }
                }
                HStack(spacing: 14) {
                    StatTile(title: "Open", value: open.count)
                    StatTile(title: "In progress", value: open.count { $0.status == .doing })
                    StatTile(title: "Overdue", value: late, color: late > 0 ? .red : nil)
                    StatTile(title: "Done", value: items.count - open.count)
                }
                if !items.isEmpty { LaneBreakdown(lanes: model.library.lanes(in: project.id), items: items) }
                if !due.isEmpty { ItemPanel(title: "Due Next", items: Array(due)) }
                if !modules.isEmpty { ModuleProgress(modules: modules, items: items) }
            }
            .padding(20)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: Int
    var color: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                .foregroundStyle(color ?? .primary)
            Text(title).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panelSurface(radius: 18)
        .accessibilityElement(children: .combine)
    }
}

/// One bar for the whole project, split by lane, with every lane named and counted under it.
private struct LaneBreakdown: View {
    let lanes: [Lane]
    let items: [WorkItem]

    var body: some View {
        let counts = lanes.map { lane in (lane: lane, count: items.count { $0.laneID == lane.id }) }
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { proxy in
                let shown = counts.filter { $0.count > 0 }
                let width = proxy.size.width - CGFloat(shown.count - 1) * 2
                HStack(spacing: 2) {
                    ForEach(shown, id: \.lane.id) { entry in
                        Rectangle()
                            .fill(.tint.opacity(opacity(of: entry.lane)))
                            .frame(width: width * CGFloat(entry.count) / CGFloat(items.count))
                    }
                }
            }
            .frame(height: 12)
            .clipShape(.capsule)
            .accessibilityHidden(true)
            FlowLayout(spacing: 16) {
                ForEach(counts, id: \.lane.id) { entry in
                    HStack(spacing: 6) {
                        Circle().fill(.tint.opacity(opacity(of: entry.lane))).frame(width: 9, height: 9)
                        Text(entry.lane.name)
                        Text(entry.count, format: .number).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
        .padding(16)
        .panelSurface(radius: 18)
    }

    /// Lanes run from faint to full along the board, so Done is the strongest.
    private func opacity(of lane: Lane) -> Double {
        let index = lanes.firstIndex { $0.id == lane.id } ?? 0
        return lanes.count < 2 ? 1 : 0.2 + 0.8 * Double(index) / Double(lanes.count - 1)
    }
}

private struct ModuleProgress: View {
    let modules: [Module]
    let items: [WorkItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Modules").font(.headline).padding(.leading, 6)
            VStack(spacing: 14) {
                ForEach(modules) { module in
                    let mine = items.filter { $0.moduleID == module.id }
                    let done = mine.count { $0.status == .done }
                    ProgressView(value: Double(done), total: Double(max(mine.count, 1))) {
                        HStack {
                            Text(module.name)
                            Spacer()
                            Text("\(done) of \(mine.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            .padding(16)
            .panelSurface(radius: 18)
        }
    }
}

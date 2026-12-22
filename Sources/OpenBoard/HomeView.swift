import BoardKit
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let projects = model.library.activeProjects
        Group {
            if projects.isEmpty {
                ContentUnavailableView {
                    Label("Plan Something", systemImage: "rectangle.split.3x1")
                } description: {
                    Text("Start a project, or bring one in from an OpenBoard export.")
                } actions: {
                    Button("New Project") { model.sheet = .newProject }.buttonStyle(.glassProminent)
                    Button("Import…") { model.isImporting = true }.buttonStyle(.glass)
                }
            } else {
                content(projects)
            }
        }
        .navigationTitle("Home")
        .navigationSubtitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Quick Open", systemImage: "magnifyingglass") { model.showsPalette = true }
                    .help("Quick Open (⌘K)")
            }
        }
    }

    private func content(_ projects: [Project]) -> some View {
        let open = model.library.openItems
        let today = Day.today, week = today.adding(days: 7)
        let late = open.filter { $0.due.map { $0 < today } ?? false }.sorted { $0.due! < $1.due! }
        let soon = open.filter { $0.due.map { $0 >= today && $0 < week } ?? false }.sorted { $0.due! < $1.due! }
        let doing = open.filter { $0.status == .doing }.sorted { $0.priority > $1.priority }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                    ForEach(projects) { ProjectTile(project: $0) }
                }
                if !late.isEmpty { ItemPanel(title: "Overdue", items: late) }
                if !soon.isEmpty { ItemPanel(title: "Due This Week", items: soon) }
                if !doing.isEmpty { ItemPanel(title: "In Progress", items: doing) }
            }
            .padding(20)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ProjectTile: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.library.items(in: project.id)
        let done = items.count { $0.status == .done }
        Button { model.destination = .project(project.id) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProjectBadge(project: project)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(project.name).font(.headline).lineLimit(1)
                        Text("\(items.count - done) open").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                ProgressView(value: Double(done), total: Double(max(items.count, 1)))
                    .tint(Theme(project).accent)
                    .accessibilityLabel("\(done) of \(items.count) done")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .cardSurface(radius: 18)
        }
        .buttonStyle(.plain)
        .contextMenu { ProjectMenu(project: project) }
    }
}

/// A titled list of items on a material panel.
struct ItemPanel: View {
    let title: String
    let items: [WorkItem]
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.headline)
                Text(items.count, format: .number).foregroundStyle(.secondary)
            }
            .padding(.leading, 6)
            VStack(spacing: 0) {
                ForEach(items) { item in
                    Button { model.open(item) } label: { ItemRow(item: item) }
                        .buttonStyle(.plain)
                        .contextMenu { ItemMenu(ids: [item.id]) }
                    if item.id != items.last?.id { Divider().padding(.leading, 38) }
                }
            }
            .padding(.vertical, 4)
            .panelSurface(radius: 18)
        }
    }
}

private struct ItemRow: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind.symbol).foregroundStyle(item.kind.color).frame(width: 18)
            Text(model.library.reference(item)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            Text(item.title).lineLimit(1)
            Spacer()
            if item.priority != .none { PriorityIcon(priority: item.priority) }
            if let due = item.due { DueChip(due: due, isDone: item.status == .done) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(.rect)
    }
}

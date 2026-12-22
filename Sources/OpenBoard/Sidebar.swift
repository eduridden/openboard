import BoardKit
import SwiftUI

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let projects = model.library.activeProjects
        List(selection: $model.destination) {
            Label("Home", systemImage: "house").tag(Destination.home)

            Section("Projects") {
                ForEach(projects) { project in
                    ProjectRow(project: project)
                        .tag(Destination.project(project.id))
                        .contextMenu { ProjectMenu(project: project) }
                }
                .onMove { source, target in
                    guard let index = source.first else { return }
                    let before = projects.indices.contains(target) ? projects[target].id : nil
                    model.edit("Reorder Projects") { $0.moveProject(projects[index].id, before: before) }
                }
            }

            if let project = model.project {
                let pinned = model.library.pinnedItems(in: project.id)
                if !pinned.isEmpty {
                    Section("Pinned") {
                        ForEach(pinned) { item in
                            Button { model.open(item) } label: {
                                Label(item.title, systemImage: item.kind.symbol).lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Unpin") { model.edit("Unpin") { $0.togglePin(item.id) } }
                            }
                        }
                    }
                }
                let modules = model.library.modules(in: project.id)
                if !modules.isEmpty {
                    Section("Modules") {
                        ForEach(modules) { ModuleRow(module: $0) }
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            HStack {
                Button("New Project", systemImage: "plus") { model.sheet = .newProject }
                    .buttonStyle(.glass)
                Spacer()
            }
            .padding(12)
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        Label {
            Text(project.name).lineLimit(1)
        } icon: {
            SidebarProjectIcon(project: project)
        }
        .badge(model.library.openItems.count { $0.projectID == project.id && $0.status == .doing })
    }
}

/// In the project's color, except on the filled selection, where that color could disappear.
private struct SidebarProjectIcon: View {
    let project: Project
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        ProjectIcon(project: project, size: 13)
            .foregroundStyle(prominence == .increased ? .white : Theme(project).accent)
    }
}

/// Clicking a module filters the board to it; clicking again shows everything.
private struct ModuleRow: View {
    let module: Module
    @Environment(AppModel.self) private var model

    var body: some View {
        let isOn = model.filter.moduleIDs == [module.id]
        Button {
            model.filter.moduleIDs = isOn ? [] : [module.id]
            if model.page == .overview { model.page = .board }
        } label: {
            HStack {
                Label(module.name, systemImage: isOn ? "shippingbox.fill" : "shippingbox").lineLimit(1)
                Spacer()
                if isOn { Image(systemName: "line.3.horizontal.decrease").foregroundStyle(.tint) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ProjectMenu: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Project Settings…") { model.sheet = .project(project.id) }
        Button("Show Archived Items…") { model.sheet = .archive(project.id) }
        Button("Export…") { model.export(only: project) }
        Divider()
        Button("Archive Project") {
            model.edit("Archive Project") { library in
                var project = project
                project.archived = true
                try library.update(project)
            }
        }
        Button("Delete Project…", role: .destructive) { model.pendingProjectDelete = project }
    }
}

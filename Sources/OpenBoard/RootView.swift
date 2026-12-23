import BoardKit
import SwiftUI
import UniformTypeIdentifiers

/// The menu commands act on the main window and its selection, so they run only when it is the one in front.
enum MainWindow {
    private static weak var window: NSWindow?

    /// Asked of AppKit at the moment a command runs, so no command depends on a menu having been greyed in time.
    /// The key window must be the main one, or hang from it: a sheet and a dialog on a sheet through `sheetParent`,
    /// a popover through `parent`. No key window, or one that can't be traced to it, is not the main window.
    static var isInFront: Bool {
        guard let window else { return false }
        return sequence(first: NSApp.keyWindow, next: { $0?.sheetParent ?? $0?.parent })
            .prefix(8)
            .contains { $0 === window }
    }

    /// Tells `MainWindow` which window it is in. Only `RootView` may hold one.
    struct Reader: NSViewRepresentable {
        final class ReaderView: NSView {
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                if let window { MainWindow.window = window }
            }
        }

        func makeNSView(context: Context) -> ReaderView { ReaderView() }
        func updateNSView(_ view: ReaderView, context: Context) {}
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var model = model
        Group {
            if let failure = model.loadFailure {
                LoadFailureView(failure: failure, folder: model.store.folder)
            } else {
                split
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .background { MainWindow.Reader() }
        .containerBackground(for: .window) { Backdrop(theme: Theme(model.project)) }
        .tint(Theme(model.project).accent)
        .onChange(of: undoManager, initial: true) { model.undoManager = undoManager }
        .sheet(item: $model.sheet) { sheet in
            SheetContent(sheet: sheet).tint(Theme(model.project).accent)
        }
        .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.json]) { model.importFile($0) }
        .confirmationDialog(importTitle, item: $model.pendingImport) { pending in
            // On the next turn, so that a question asked again is not closed along with this one.
            Button("Import", role: .destructive) { Task { model.confirmImport(pending) } }
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { pending in
            // Verbatim: a name from a file is never read as Markdown or as a key to translate.
            Text(verbatim: pending.isAgain
                ? "The board changed while this was open, so nothing was imported.\n\(pending.preview.message)"
                : pending.preview.message)
        }
        .confirmationDialog(deleteTitle, item: $model.pendingDelete) { ids in
            Button("Delete", role: .destructive) { model.delete(ids) }
        } message: { _ in
            Text("Archive instead to keep the item and its history.")
        }
        .confirmationDialog("Delete Project?", item: $model.pendingProjectDelete) { project in
            Button("Delete \(project.name)", role: .destructive) {
                model.edit("Delete Project") { $0.deleteProject(project.id) }
            }
        } message: { project in
            Text("This also deletes its \(model.library.items.count { $0.projectID == project.id }) items.")
        }
        .alert("Something Went Wrong", item: $model.errorMessage) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }

    private var importTitle: String {
        model.pendingImport?.preview.replacesSomething == true ? "Import and Replace?" : "Import This File?"
    }

    private var deleteTitle: String {
        let ids = model.pendingDelete ?? []
        if ids.count == 1, let item = ids.first.flatMap(model.library.item) { return "Delete “\(item.title)”?" }
        return "Delete \(ids.count) Items?"
    }

    private var split: some View {
        NavigationSplitView {
            Sidebar().navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
        } detail: {
            Group {
                if let project = model.project {
                    ProjectView(project: project).id(project.id)
                } else {
                    HomeView()
                }
            }
        }
        .overlay {
            if model.showsPalette { PaletteOverlay().transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.14), value: model.showsPalette)
    }
}

private struct SheetContent: View {
    let sheet: Sheet
    @Environment(AppModel.self) private var model

    var body: some View {
        switch sheet {
        case .newItem(let projectID, let laneID): NewItemSheet(projectID: projectID, laneID: laneID)
        case .newProject: NewProjectSheet()
        case .project(let id):
            if let project = model.library.project(id) { ProjectSheet(project: project) }
        case .archive(let id):
            if let project = model.library.project(id) { ArchiveSheet(project: project) }
        }
    }
}

private struct LoadFailureView: View {
    let failure: LoadFailure
    let folder: URL

    var body: some View {
        ContentUnavailableView {
            Label("Can't Open Your Data", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("\(failure.advice)\n\n\(failure.message)")
        } actions: {
            Button("Show in Finder") { NSWorkspace.shared.open(folder) }
                .buttonStyle(.glassProminent)
        }
    }
}

struct ProjectView: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.page {
            case .board: BoardView(project: project)
            case .list: ItemTable(project: project)
            case .overview: OverviewView(project: project)
            }
        }
        // With the inspector open the default background is solid white or black, and hides the backdrop.
        .toolbarBackground(.ultraThinMaterial, for: .windowToolbar)
        .navigationTitle(project.name)
        .navigationSubtitle(subtitle)
        .searchable(text: $model.search, placement: .toolbar, prompt: "Filter \(project.name)")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $model.page) {
                    ForEach(Page.allCases, id: \.self) { page in
                        Label(page.title, systemImage: page.symbol).tag(page)
                    }
                }
                .pickerStyle(.tabs)
                .help("Board, list, or overview")
            }
            ToolbarItem(placement: .primaryAction) { FilterMenu(project: project) }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                Button("New Item", systemImage: "plus") { model.newItem() }
                    .buttonStyle(.glassProminent)
                    .help("New item (⌘N)")
            }
            .visibilityPriority(.high)
        }
        .inspector(isPresented: $model.showsInspector) {
            InspectorView()
                .inspectorColumnWidth(min: 270, ideal: 310, max: 420)
                .toolbar {
                    ToolbarItem {
                        Button("Inspector", systemImage: "sidebar.trailing") { model.showsInspector.toggle() }
                            .help("Show or hide the inspector (⌥⌘I)")
                    }
                }
        }
    }

    private var subtitle: String {
        let open = model.library.items(in: project.id).count { $0.status != .done }
        return open == 1 ? "1 open item" : "\(open) open items"
    }
}

private struct FilterMenu: View {
    let project: Project
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Menu {
            Menu("Type") {
                ForEach(Kind.allCases, id: \.self) { Toggle($0.title, isOn: $model.filter.kinds.contains($0)) }
            }
            Menu("Priority") {
                ForEach(Priority.allCases.reversed(), id: \.self) { Toggle($0.title, isOn: $model.filter.priorities.contains($0)) }
            }
            let tags = model.library.tags(in: project.id)
            if !tags.isEmpty {
                Menu("Label") { ForEach(tags) { Toggle($0.name, isOn: $model.filter.tagIDs.contains($0.id)) } }
            }
            let modules = model.library.modules(in: project.id)
            if !modules.isEmpty {
                Menu("Module") { ForEach(modules) { Toggle($0.name, isOn: $model.filter.moduleIDs.contains($0.id)) } }
            }
            Divider()
            Button("Clear Filter") { model.filter = Filter() }.disabled(!model.filter.isActive)
        } label: {
            Label("Filter", systemImage: model.filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
        }
        .menuIndicator(.hidden)
        .help(model.filter.isActive ? "Filter is on" : "Filter")
    }
}

extension Binding {
    /// Whether the set holds `member`, as something a toggle can switch.
    func contains<Member: Hashable>(_ member: Member) -> Binding<Bool> where Value == Set<Member> {
        Binding<Bool>(
            get: { wrappedValue.contains(member) },
            set: { isOn in if isOn { wrappedValue.insert(member) } else { wrappedValue.remove(member) } }
        )
    }
}

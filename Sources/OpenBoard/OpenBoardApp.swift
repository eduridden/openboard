import BoardKit
import SwiftUI

@main
struct OpenBoardApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @AppStorage(Setting.appearance) private var appearance = Appearance.system

    var body: some Scene {
        Window("OpenBoard", id: "main") {
            RootView()
                .environment(delegate.model)
                .onChange(of: appearance) { NSApp.appearance = appearance.nsAppearance }
        }
        .defaultSize(width: 1280, height: 800)
        .windowToolbarStyle(.unified)
        .commands { AppCommands(model: delegate.model) }

        // SwiftUI lists it in the Window menu. It opens only from there: not at launch, and not restored from last time.
        Window(AgentChangesWindow.title, id: AgentChangesWindow.id) {
            BoardHistoryView().environment(delegate.model)
        }
        .defaultSize(width: 620, height: 640)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Settings {
            SettingsView().environment(delegate.model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    /// Before the first window, so it never draws in one appearance and then switches.
    func applicationWillFinishLaunching(_ notification: Notification) {
        let saved = UserDefaults.standard.string(forKey: Setting.appearance).flatMap(Appearance.init)
        NSApp.appearance = saved?.nsAppearance
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct AppCommands: Commands {
    let model: AppModel
    @FocusedValue(\.agentChangesInFront) private var agentChangesInFront

    /// Every command here acts on the main window or its selection, so from Settings, Agent Changes or any other
    /// window it does nothing. Nor while the data can't be read: the window then shows that in place of the board.
    private func onMainWindow(_ action: () -> Void) {
        guard model.loadFailure == nil, MainWindow.isInFront else { return }
        action()
    }

    /// In a text field ⌘⌫ means "delete to the start of the line", and the menu gets the key first. That changes only
    /// the field, so it works in any window, the export panel included.
    private func delete() {
        if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
            text.deleteToBeginningOfLine(nil)
        } else {
            onMainWindow { model.requestDelete(model.selection) }
        }
    }

    var body: some Commands {
        SidebarCommands()
        CommandGroup(replacing: .newItem) {
            Button("New Item…") { onMainWindow { model.newItem() } }
                .keyboardShortcut("n")
                .disabled(model.library.activeProjects.isEmpty)
            Button("New Project…") { onMainWindow { model.sheet = .newProject } }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .importExport) {
            Button("Import…") { onMainWindow { model.isImporting = true } }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Export Everything…") { onMainWindow { model.export() } }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button("Export Project…") { onMainWindow { model.export(only: model.project) } }
                .disabled(model.project == nil)
        }
        CommandGroup(after: .toolbar) {
            ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, page in
                Button("Show \(page.title)") { onMainWindow { model.page = page } }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    .disabled(model.project == nil)
            }
            Button(model.showsInspector ? "Hide Inspector" : "Show Inspector") {
                onMainWindow { model.showsInspector.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(model.project == nil)
            Divider()
        }
        CommandMenu("Go") {
            Button("Quick Open…") { onMainWindow { model.showsPalette.toggle() } }
                .keyboardShortcut("k")
            Button("Home") { onMainWindow { model.destination = .home } }
                .keyboardShortcut("0")
            Divider()
            ForEach(Array(model.library.activeProjects.prefix(9).enumerated()), id: \.element.id) { index, project in
                Button(project.name) { onMainWindow { model.destination = .project(project.id) } }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control)
            }
        }
        CommandMenu("Item") {
            Group {
                Button("Mark as Done") { onMainWindow { model.complete(model.selection) } }
                    .keyboardShortcut(.return)
                Button("Move to Next Lane") { onMainWindow { model.shift(model.selection, by: 1) } }
                    .keyboardShortcut("]")
                Button("Move to Previous Lane") { onMainWindow { model.shift(model.selection, by: -1) } }
                    .keyboardShortcut("[")
                Divider()
                Button("Copy Reference") { onMainWindow { model.copyReferences(model.selection) } }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Button("Archive") { onMainWindow { model.archive(model.selection) } }
                    .keyboardShortcut("a", modifiers: [.command, .control])
                Button("Delete…", role: .destructive) { delete() }
                    .keyboardShortcut(.delete)
            }
            .disabled(model.selection.isEmpty || agentChangesInFront == true)
        }
        CommandMenu("Project") {
            Group {
                Button("Project Settings…") {
                    onMainWindow { if let project = model.project { model.sheet = .project(project.id) } }
                }
                .keyboardShortcut(",", modifiers: [.command, .shift])
                Button("Show Archived Items…") {
                    onMainWindow { if let project = model.project { model.sheet = .archive(project.id) } }
                }
            }
            .disabled(model.project == nil || agentChangesInFront == true)
        }
    }
}

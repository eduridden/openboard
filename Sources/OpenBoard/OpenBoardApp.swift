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

    /// In a text field ⌘⌫ means "delete to the start of the line", and the menu gets the key first.
    private func delete() {
        if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
            text.deleteToBeginningOfLine(nil)
        } else {
            model.requestDelete(model.selection)
        }
    }

    var body: some Commands {
        SidebarCommands()
        CommandGroup(replacing: .newItem) {
            Button("New Item…") { model.newItem() }
                .keyboardShortcut("n")
                .disabled(model.library.activeProjects.isEmpty)
            Button("New Project…") { model.sheet = .newProject }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .importExport) {
            Button("Import…") { model.isImporting = true }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Export Everything…") { model.export() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            Button("Export Project…") { model.export(only: model.project) }
                .disabled(model.project == nil)
        }
        CommandGroup(after: .toolbar) {
            ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, page in
                Button("Show \(page.title)") { model.page = page }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    .disabled(model.project == nil)
            }
            Button(model.showsInspector ? "Hide Inspector" : "Show Inspector") { model.showsInspector.toggle() }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(model.project == nil)
            Divider()
        }
        CommandMenu("Go") {
            Button("Quick Open…") { model.showsPalette.toggle() }
                .keyboardShortcut("k")
            Button("Home") { model.destination = .home }
                .keyboardShortcut("0")
            Divider()
            ForEach(Array(model.library.activeProjects.prefix(9).enumerated()), id: \.element.id) { index, project in
                Button(project.name) { model.destination = .project(project.id) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control)
            }
        }
        CommandMenu("Item") {
            Group {
                Button("Mark as Done") { model.complete(model.selection) }
                    .keyboardShortcut(.return)
                Button("Move to Next Lane") { model.shift(model.selection, by: 1) }
                    .keyboardShortcut("]")
                Button("Move to Previous Lane") { model.shift(model.selection, by: -1) }
                    .keyboardShortcut("[")
                Divider()
                Button("Copy Reference") { model.copyReferences(model.selection) }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Button("Archive") { model.archive(model.selection) }
                    .keyboardShortcut("a", modifiers: [.command, .control])
                Button("Delete…", role: .destructive, action: delete)
                    .keyboardShortcut(.delete)
            }
            .disabled(model.selection.isEmpty)
        }
        CommandMenu("Project") {
            Group {
                Button("Project Settings…") { if let project = model.project { model.sheet = .project(project.id) } }
                    .keyboardShortcut(",", modifiers: [.command, .shift])
                Button("Show Archived Items…") { if let project = model.project { model.sheet = .archive(project.id) } }
            }
            .disabled(model.project == nil)
        }
    }
}

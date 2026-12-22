import BoardKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Setting.appearance) private var appearance = Appearance.system
    @AppStorage(Setting.backdrop) private var backdrop = 0.5
    @AppStorage(Setting.showsBacklog) private var showsBacklog = true
    @AppStorage(Setting.doneDays) private var doneDays = Setting.defaultDoneDays
    @AppStorage(Setting.asksBeforeDeleting) private var asksBeforeDeleting = true

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.rawValue.capitalized) }
                }
                Slider(value: $backdrop, in: 0...1) { Text("Project color") } minimumValueLabel: {
                    Text("None")
                } maximumValueLabel: {
                    Text("Full")
                }
            }
            Section("Board") {
                Toggle("Show the backlog", isOn: $showsBacklog)
                Picker("Show done items from", selection: $doneDays) {
                    Text("The last 7 days").tag(7)
                    Text("The last 30 days").tag(30)
                    Text("Any time").tag(0)
                }
                Toggle("Ask before deleting", isOn: $asksBeforeDeleting)
            }
            let archived = model.library.projects.filter(\.archived)
            if !archived.isEmpty {
                Section("Archived Projects") {
                    ForEach(archived) { project in
                        LabeledContent(project.name) {
                            Button("Restore") {
                                model.edit("Restore Project") { library in
                                    var project = project
                                    project.archived = false
                                    try library.update(project)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                LabeledContent("Data") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.open(model.store.folder)
                    }
                }
            } footer: {
                Text("One file on this Mac, with a daily copy kept for two weeks of use.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

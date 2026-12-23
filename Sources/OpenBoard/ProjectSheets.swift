import BoardKit
import SwiftUI

struct NewProjectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState private var name = ""
    @ViewState private var key = ""
    @ViewState private var icon = "folder"
    @ViewState private var colors = Theme.presets[0]
    @FocusState private var isNameFocused: Bool

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name, prompt: Text("Personal Website")).focused($isNameFocused)
                TextField("Key", text: $key, prompt: Text(model.library.suggestedKey(for: name)))
            } footer: {
                Text("Items are numbered like \(key.isEmpty ? model.library.suggestedKey(for: name) : key.uppercased())-1.")
                    .foregroundStyle(.secondary)
            }
            LookSection(icon: $icon, colors: $colors)
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 460)
        .onAppear { isNameFocused = true }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Create", action: create).disabled(name.trimmed.isEmpty)
            }
        }
    }

    private func create() {
        var id: String?
        model.edit("New Project") { id = try $0.addProject(name: name, key: key, icon: icon, colors: colors).id }
        guard let id else { return }
        model.destination = .project(id)
        dismiss()
    }
}

/// Icon and colors.
private struct LookSection: View {
    @Binding var icon: String
    @Binding var colors: [String]

    private static let symbols = [
        "folder", "globe", "hammer", "house", "graduationcap", "book", "briefcase", "cart", "heart", "star", "bolt", "leaf",
        "airplane", "car", "camera", "music.note", "gamecontroller", "paintbrush", "wrench.and.screwdriver", "cpu", "terminal",
        "doc.text", "chart.bar", "lightbulb", "flag", "person.2", "building.columns", "brain", "sparkles", "calendar",
    ]

    /// The user's own icons, read when the form appears.
    @ViewState private var custom: [String] = []

    var body: some View {
        Section("Colors") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40))], spacing: 10) {
                ForEach(Theme.presets, id: \.self) { preset in
                    Button { colors = preset } label: {
                        Circle()
                            .fill(LinearGradient(colors: preset.compactMap(Color.init(hex:)), startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 30, height: 30)
                            .padding(3)
                            .overlay { if colors == preset { Circle().strokeBorder(.primary, lineWidth: 2) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Colors \(Theme.presets.firstIndex(of: preset)! + 1)")
                    .accessibilityAddTraits(colors == preset ? .isSelected : [])
                }
            }
            HStack {
                Text("Custom")
                Spacer()
                ForEach(colors.indices, id: \.self) { index in
                    ColorPicker("Color \(index + 1)", selection: Binding(
                        get: { colors.indices.contains(index) ? Color(hex: colors[index]) ?? .gray : .gray },
                        set: { color in if let hex = color.hex, colors.indices.contains(index) { colors[index] = hex } }
                    ), supportsOpacity: false)
                    .labelsHidden()
                }
                Button("Add Color", systemImage: "plus") { colors.append(colors.last ?? "#6E5BF0") }
                    .disabled(colors.count >= 3)
                Button("Remove Color", systemImage: "minus") { colors.removeLast() }
                    .disabled(colors.count < 2)
            }
            .labelStyle(.iconOnly)
        }
        Section("Icon") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 34))], spacing: 6) {
                ForEach(custom + Self.symbols, id: \.self) { symbol in
                    Button { icon = symbol } label: {
                        Group {
                            if CustomIcon.isCustom(symbol) { IconView(icon: symbol, size: 14) } else { Image(systemName: symbol) }
                        }
                            .frame(width: 32, height: 28)
                            .background(icon == symbol ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(CustomIcon.isCustom(symbol) ? CustomIcon.name(ofIcon: symbol) : "")
                    .accessibilityAddTraits(icon == symbol ? .isSelected : [])
                }
            }
            .onAppear {
                custom = CustomIconImages.reload().keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            }
            Button("Show Icons Folder") {
                try? FileManager.default.createDirectory(at: Store.standard.icons, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Store.standard.icons)
            }
        }
    }
}

struct ProjectSheet: View {
    let project: Project
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { ProjectGeneralForm(project: project) }
            Tab("Lanes", systemImage: "rectangle.split.3x1") { LanesForm(projectID: project.id) }
            Tab("Labels", systemImage: "tag") { TagsForm(projectID: project.id) }
            Tab("Modules", systemImage: "shippingbox") { ModulesForm(projectID: project.id) }
        }
        .padding(.top, 12)
        .frame(width: 520, height: 520)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

private struct ProjectGeneralForm: View {
    @Environment(AppModel.self) private var model
    @ViewState private var edit: ProjectEdit

    init(project: Project) {
        _edit = ViewState(initialValue: ProjectEdit(project))
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $edit.draft.name).onSubmit(save)
                TextField("Key", text: $edit.draft.key).onSubmit(save)
                TextField("Notes", text: $edit.draft.notes, axis: .vertical).lineLimit(2...6)
            }
            LookSection(icon: $edit.draft.icon, colors: colors)
        }
        .formStyle(.grouped)
        .onChange(of: edit.draft.icon) { save() }
        .onChange(of: edit.draft.themeColors) { save() }
        // A save made elsewhere shows here; what was changed here is kept.
        .onChange(of: model.library.project(edit.draft.id)) { _, saved in
            if let saved { edit.takeIn(saved) }
        }
        .onDisappear(perform: save)
        // Quitting doesn't take the view down first, so a name not yet submitted is saved here.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
    }

    /// A project from an older file has a named color and no theme; show the look it has, and write it only if changed.
    private var colors: Binding<[String]> {
        let shown = edit.draft.themeColors.isEmpty ? [Color(token: edit.draft.color).hex ?? "#6E5BF0"] : edit.draft.themeColors
        return Binding(get: { shown }, set: { if $0 != shown { edit.draft.themeColors = $0 } })
    }

    private func save() {
        // An agent may have saved in the last second.
        model.refresh()
        var next = edit
        next.commit { model.edit("Edit Project", $0) }
        edit = next
    }
}

private struct LanesForm: View {
    let projectID: String
    @Environment(AppModel.self) private var model
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        let lanes = model.library.lanes(in: projectID)
        VStack(spacing: 0) {
            List {
                ForEach(lanes) { lane in
                    HStack {
                        CommitField(text: lane.name, action: "Rename Lane") { try $0.renameLane(lane.id, to: $1) }
                        Picker("Counts as", selection: Binding(
                            get: { lane.status },
                            set: { status in model.edit("Change Lane") { try $0.setStatus(status, ofLane: lane.id) } }
                        )) {
                            ForEach(Status.allCases, id: \.self) { Text($0.title) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        DeleteButton {
                            $pendingDelete.ask("Delete the lane “\(lane.name)”?") {
                                model.edit("Delete Lane") { try $0.deleteLane(lane.id) }
                            }
                        }
                            .disabled(lanes.count < 2)
                    }
                }
                .onMove { source, target in
                    guard let index = source.first else { return }
                    let before = lanes.indices.contains(target) ? lanes[target].id : nil
                    model.edit("Move Lane") { $0.moveLane(lanes[index].id, before: before) }
                }
            }
            .scrollContentBackground(.hidden)
            AddRow(prompt: "New lane") { name in model.edit("Add Lane") { try $0.addLane(to: projectID, name: name) } }
        }
        .confirmsDelete($pendingDelete)
    }
}

private struct TagsForm: View {
    let projectID: String
    @Environment(AppModel.self) private var model
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        let tags = model.library.tags(in: projectID)
        VStack(spacing: 0) {
            List(tags) { tag in
                HStack {
                    Menu {
                        ForEach(Color.tokens, id: \.self) { token in
                            Button(token.capitalized) { model.edit("Edit Label") { $0.setColor(token, ofTag: tag.id) } }
                        }
                    } label: {
                        Image(systemName: "circle.fill").foregroundStyle(Color(token: tag.color))
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .accessibilityLabel("Color: \(tag.color)")
                    CommitField(text: tag.name, action: "Edit Label") { try $0.renameTag(tag.id, to: $1) }
                    DeleteButton {
                        $pendingDelete.ask("Delete the label “\(tag.name)”?") { model.edit("Delete Label") { $0.deleteTag(tag.id) } }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            AddRow(prompt: "New label") { name in
                model.edit("Add Label") { try $0.addTag(to: projectID, name: name, color: Color.tokens[tags.count % Color.tokens.count]) }
            }
        }
        .confirmsDelete($pendingDelete)
    }
}

private struct ModulesForm: View {
    let projectID: String
    @Environment(AppModel.self) private var model
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        VStack(spacing: 0) {
            List(model.library.modules(in: projectID)) { module in
                HStack {
                    CommitField(text: module.name, action: "Rename Module") { try $0.renameModule(module.id, to: $1) }
                    DeleteButton {
                        $pendingDelete.ask("Delete the module “\(module.name)”?") {
                            model.edit("Delete Module") { $0.deleteModule(module.id) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            AddRow(prompt: "New module") { name in model.edit("Add Module") { try $0.addModule(to: projectID, name: name) } }
        }
        .confirmsDelete($pendingDelete)
    }
}

/// A name that saves on Return, when focus leaves, when the field goes away and on quit, and goes back to the old one
/// if it's refused.
private struct CommitField: View {
    let text: String
    /// The edit's name in the Undo menu.
    let action: String
    let rename: (inout Library, String) throws -> Void
    @Environment(AppModel.self) private var model
    @ViewState private var edit: NameEdit
    @FocusState private var isFocused: Bool

    init(text: String, action: String, rename: @escaping (inout Library, String) throws -> Void) {
        (self.text, self.action, self.rename) = (text, action, rename)
        _edit = ViewState(initialValue: NameEdit(saved: text))
    }

    var body: some View {
        TextField("Name", text: $edit.typed)
            .labelsHidden()
            .textFieldStyle(.plain)
            .focused($isFocused)
            // A save made elsewhere shows here; what was typed here is kept.
            .onChange(of: text, initial: true) { edit.takeIn(text) }
            .onSubmit(save)
            .onChange(of: isFocused) { if !isFocused { save() } }
            .onDisappear(perform: save)
            // Quitting doesn't take the view down first.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
    }

    private func save() {
        var next = edit
        next.commit(save: { model.edit(action, $0) }, rename: rename)
        edit = next
    }
}

private struct AddRow: View {
    let prompt: String
    let add: (String) -> Bool
    @ViewState private var name = ""

    var body: some View {
        HStack {
            TextField(prompt, text: $name, prompt: Text(prompt)).labelsHidden().onSubmit(submit)
            Button("Add", action: submit).disabled(name.trimmed.isEmpty)
        }
        .padding(14)
    }

    private func submit() {
        if !name.trimmed.isEmpty, add(name) { name = "" }
    }
}

private struct DeleteButton: View {
    let action: () -> Void

    var body: some View {
        Button("Delete", systemImage: "minus.circle", role: .destructive, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
    }
}

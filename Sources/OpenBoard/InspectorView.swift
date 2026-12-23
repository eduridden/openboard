import BoardKit
import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let item = model.selectedItem {
            ItemInspector(item: item).id(item.id)
        } else {
            ContentUnavailableView(
                model.selection.count > 1 ? "\(model.selection.count) Items Selected" : "No Selection",
                systemImage: "sidebar.trailing",
                description: Text(model.selection.count > 1 ? "Right-click to change them together." : "Select an item to see its details.")
            )
        }
    }
}

private struct ItemInspector: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model
    @ViewState private var tab = Tab.details

    enum Tab: String, CaseIterable { case details, history }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue.capitalized) }
            }
            .pickerStyle(.tabs)
            .labelsHidden()
            .padding(12)
            switch tab {
            case .details: DetailsForm(item: item)
            case .history: HistoryList(changes: model.library.history(of: item.id))
            }
        }
    }
}

private struct DetailsForm: View {
    let item: WorkItem
    @Environment(AppModel.self) private var model
    @ViewState private var title: TitleEdit
    @ViewState private var draft: NotesDraft
    /// How many times an import had dropped this item's typed notes when `draft` was last brought up to date.
    @ViewState private var seenDiscards: Int
    @ViewState private var isEditingNotes = false
    @FocusState private var focus: Field?

    enum Field { case title, notes }

    init(item: WorkItem) {
        self.item = item
        _title = ViewState(initialValue: TitleEdit(saved: item.title))
        _draft = ViewState(initialValue: NotesDrafts.draft(for: item))
        _seenDiscards = ViewState(initialValue: NotesDrafts.discards(of: item.id))
    }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $title.typed, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .labelsHidden()
                    .focused($focus, equals: .title)
                    .onSubmit(commit)
            } header: {
                Text(model.library.reference(item)).foregroundStyle(.secondary)
            }
            if !item.agent.isEmpty {
                Section {
                    LabeledContent {
                        Button("Release") { model.edit("Release") { $0.release(item.id) } }
                    } label: {
                        Label("\(item.agent) is working on this", systemImage: "sparkles")
                    }
                }
            }
            Section {
                Picker("Lane", selection: Binding(get: { item.laneID }, set: { lane in model.move([item.id], toLane: lane) })) {
                    ForEach(model.library.lanes(in: item.projectID)) { Label($0.name, systemImage: $0.status.symbol).tag($0.id) }
                }
                Picker("Type", selection: field(\.kind, "Change Type")) {
                    ForEach(Kind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol) }
                }
                Picker("Priority", selection: field(\.priority, "Change Priority")) {
                    ForEach(Priority.allCases.reversed(), id: \.self) { Text($0.title) }
                }
                Picker("Module", selection: field(\.moduleID, "Change Module")) {
                    Text("None").tag(String?.none)
                    ForEach(model.library.modules(in: item.projectID)) { Text($0.name).tag(Optional($0.id)) }
                }
                DueDateRow(due: field(\.due, "Change Due Date"))
                TagsRow(projectID: item.projectID, tagIDs: field(\.tagIDs, "Change Labels"))
            }
            Section {
                if isEditingNotes {
                    TextEditor(text: $draft.typed)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 200)
                        .focused($focus, equals: .notes)
                        .accessibilityLabel("Notes")
                        // Asked for before the editor is in the window, the focus goes to the title instead.
                        .task {
                            try? await Task.sleep(for: .milliseconds(100))
                            if !Task.isCancelled { focus = .notes }
                        }
                        .onExitCommand { isEditingNotes = false }
                } else if draft.typed.trimmed.isEmpty {
                    Button("Add notes…") { isEditingNotes = true }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                } else {
                    MarkdownView(text: draft.typed, toggle: toggleTask)
                }
            } header: {
                HStack {
                    Text("Notes")
                    Spacer()
                    if isEditingNotes || !draft.typed.trimmed.isEmpty {
                        Button(isEditingNotes ? "Done" : "Edit") { isEditingNotes.toggle() }
                            .buttonStyle(.borderless)
                            .help(isEditingNotes ? "Show the notes formatted" : "Edit the notes as Markdown")
                    }
                }
            }
            LinksSection(item: item)
            ImagesSection(item: item)
            Section {
                LabeledContent("Created", value: item.createdAt.asDate, format: .dateTime.day().month().year().hour().minute())
                if let done = item.completedAt {
                    LabeledContent("Completed", value: done.asDate, format: .dateTime.day().month().year().hour().minute())
                }
                if let commit = item.commitID { LabeledContent("Commit", value: String(commit.prefix(7))) }
            }
            .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onChange(of: focus) { old, _ in
            commit()
            // Clicking elsewhere finishes the notes.
            if old == .notes { isEditingNotes = false }
        }
        .onChange(of: isEditingNotes) { commit() }
        // Opening the item again takes in what was saved meanwhile, and tries a failed save once more.
        .onAppear {
            title.takeIn(item.title)
            var next = dropImported()
            next.takeIn(item.notes)
            next.retry()
            draft = next
        }
        .onDisappear(perform: commit)
        // Quitting doesn't take the view down first. A save that failed earlier gets one more try.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            title.retry()
            draft.retry()
            commit()
        }
        // Saves a second after typing stops.
        .task(id: [title.typed, draft.typed]) {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { commit() }
        }
        // Undo, or an agent's edit, shows here; what is being typed is kept.
        .onChange(of: item.title) { _, new in title.takeIn(new) }
        .onChange(of: item.notes) { _, new in draft.takeIn(new) }
        .onChange(of: draft) { NotesDrafts.hold(dropImported(), for: item.id) }
        .onChange(of: model.discardedDrafts) { _ = dropImported() }
    }

    /// The draft to work with. If an import has dropped this item's typing since, that is the saved notes, and `draft`
    /// is set to them. Call this before the draft is held or saved.
    private func dropImported() -> NotesDraft {
        let count = NotesDrafts.discards(of: item.id)
        let saved = model.library.item(item.id)?.notes ?? item.notes
        let next = NotesDrafts.current(draft, for: item.id, seen: seenDiscards, saved: saved)
        if count != seenDiscards { (draft, seenDiscards) = (next, count) }
        return next
    }

    private func commit() {
        // Held first: the view may be on its way out, and the item or the file may be unreadable just now.
        var next = dropImported()
        NotesDrafts.hold(next, for: item.id)
        // An agent may have saved in the last second.
        model.refresh()
        guard let current = model.library.item(item.id) else { return }
        // An item can't lose its title: clearing the field and leaving puts the old one back.
        if title.typed.trimmed.isEmpty {
            if focus != .title { title = TitleEdit(saved: current.title) }
        } else {
            var edited = title
            edited.commit(to: item.id) { model.edit("Edit Title", $0) }
            title = edited
        }
        next.commit(to: item.id) { model.edit("Edit Notes", $0) }
        draft = next
        // State set while the view is going is not sure to be seen by `onChange`.
        NotesDrafts.hold(next, for: item.id)
    }

    private func toggleTask(line: Int, text: String) {
        var next = dropImported()
        if next.toggleUnsavedTask(line: line, text: text, of: item.id, save: { model.edit("Check Off", $0) }) {
            draft = next
            NotesDrafts.hold(next, for: item.id)
        } else {
            model.update(item.id, "Check Off") { $0.notes = Markdown.togglingTask(line: line, text: text, in: $0.notes) }
        }
    }

    private func field<Value>(_ path: WritableKeyPath<WorkItem, Value>, _ name: String) -> Binding<Value> {
        Binding(get: { item[keyPath: path] }, set: { value in model.update(item.id, name) { $0[keyPath: path] = value } })
    }
}

struct DueDateRow: View {
    @Binding var due: Day?
    @ViewState private var isPicking = false

    var body: some View {
        LabeledContent("Due") {
            Button(due?.short ?? "None") { isPicking = true }
                .popover(isPresented: $isPicking, arrowEdge: .bottom) {
                    VStack(spacing: 10) {
                        HStack {
                            Button("Today") { pick(.today) }
                            Button("Tomorrow") { pick(Day.today.adding(days: 1)) }
                            Button("Next Week") { pick(Day.today.adding(days: 7)) }
                        }
                        DatePicker(
                            "Due date",
                            selection: Binding(get: { (due ?? .today).date }, set: { due = Day($0) }),
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        Button("No Due Date") { pick(nil) }.disabled(due == nil)
                    }
                    .padding(14)
                }
        }
    }

    private func pick(_ day: Day?) {
        due = day
        isPicking = false
    }
}

struct TagsRow: View {
    let projectID: String
    @Binding var tagIDs: [String]
    @Environment(AppModel.self) private var model

    var body: some View {
        let tags = model.library.tags(in: projectID)
        LabeledContent("Labels") {
            Menu {
                ForEach(tags) { tag in
                    Toggle(tag.name, isOn: Binding(
                        get: { tagIDs.contains(tag.id) },
                        set: { isOn in if isOn { tagIDs.append(tag.id) } else { tagIDs.removeAll { $0 == tag.id } } }
                    ))
                }
                if tags.isEmpty { Text("Add labels in Project Settings") }
            } label: {
                Text(tagIDs.isEmpty ? "None" : tags.filter { tagIDs.contains($0.id) }.map(\.name).joined(separator: ", "))
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct HistoryList: View {
    let changes: [Change]

    var body: some View {
        List(Array(changes.enumerated()), id: \.offset) { _, change in
            VStack(alignment: .leading, spacing: 2) {
                Text(summary(change)).lineLimit(3)
                HStack {
                    Text(change.at.asDate, format: .dateTime.day().month().hour().minute())
                    if !change.actor.isEmpty { Text("by \(change.actor)") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if changes.isEmpty { ContentUnavailableView("No History", systemImage: "clock") }
        }
    }

    private func summary(_ change: Change) -> String {
        switch (change.field, change.old.isEmpty, change.new.isEmpty) {
        case ("created", _, _): "Created"
        case ("archived", _, let restored): restored ? "Restored" : "Archived"
        case ("notes", _, _): "Edited notes"
        case ("link", true, _), ("image", true, _): "Added \(change.field) \(change.new)"
        case ("link", _, true), ("image", _, true): "Removed \(change.field) \(change.old)"
        case (let field, true, _): "Set \(field) to \(change.new)"
        case (let field, _, true): "Cleared \(field) (was \(change.old))"
        case (let field, _, _): "Changed \(field) from \(change.old) to \(change.new)"
        }
    }
}

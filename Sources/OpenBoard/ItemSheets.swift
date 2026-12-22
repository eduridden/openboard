import BoardKit
import SwiftUI

struct NewItemSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState private var draft: WorkItem
    @AppStorage("createsMore") private var createsMore = false
    @FocusState private var isTitleFocused: Bool

    init(projectID: String, laneID: String?) {
        _draft = ViewState(initialValue: WorkItem(projectID: projectID, laneID: laneID ?? "", title: ""))
    }

    var body: some View {
        let lanes = model.library.lanes(in: draft.projectID)
        Form {
            Section {
                TextField("Title", text: $draft.title, prompt: Text("What needs doing?"))
                    .font(.title3)
                    .focused($isTitleFocused)
                TextField("Notes", text: $draft.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(3...10)
            }
            Section {
                Picker("Project", selection: $draft.projectID) {
                    ForEach(model.library.activeProjects) { Text($0.name).tag($0.id) }
                }
                Picker("Lane", selection: $draft.laneID) {
                    ForEach(lanes) { Label($0.name, systemImage: $0.status.symbol).tag($0.id) }
                }
                Picker("Type", selection: $draft.kind) {
                    ForEach(Kind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol) }
                }
                Picker("Priority", selection: $draft.priority) {
                    ForEach(Priority.allCases.reversed(), id: \.self) { Text($0.title) }
                }
                Picker("Module", selection: $draft.moduleID) {
                    Text("None").tag(String?.none)
                    ForEach(model.library.modules(in: draft.projectID)) { Text($0.name).tag(Optional($0.id)) }
                }
                DueDateRow(due: $draft.due)
                TagsRow(projectID: draft.projectID, tagIDs: $draft.tagIDs)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 520)
        .onAppear {
            if draft.laneID.isEmpty { draft.laneID = defaultLane(of: draft.projectID) }
            isTitleFocused = true
        }
        .onChange(of: draft.projectID) { _, id in
            // Lanes, labels, and modules belong to one project.
            draft.laneID = defaultLane(of: id)
            draft.tagIDs = []
            draft.moduleID = nil
        }
        .toolbar {
            ToolbarItem(placement: .automatic) { Toggle("Create More", isOn: $createsMore).toggleStyle(.checkbox) }
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Create", action: create).disabled(draft.title.trimmed.isEmpty)
            }
        }
    }

    /// The first To Do lane, since a new item is usually something to do.
    private func defaultLane(of projectID: String) -> String {
        let lanes = model.library.lanes(in: projectID)
        return (lanes.first { $0.status == .todo } ?? lanes.first)?.id ?? ""
    }

    private func create() {
        guard model.edit("New Item", { try $0.add(draft, at: .top) }) else { return }
        guard createsMore else { return dismiss() }
        var next = WorkItem(projectID: draft.projectID, laneID: draft.laneID, title: "")
        (next.kind, next.priority, next.moduleID, next.tagIDs) = (draft.kind, draft.priority, draft.moduleID, draft.tagIDs)
        draft = next
        isTitleFocused = true
    }
}

struct ArchiveSheet: View {
    let project: Project
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @ViewState private var pendingDelete: PendingDelete?

    var body: some View {
        let items = model.library.archivedItems(in: project.id)
        List(items) { item in
            HStack {
                Text(model.library.reference(item)).foregroundStyle(.secondary).monospacedDigit()
                Text(item.title).lineLimit(1)
                Spacer()
                Button("Restore") { model.edit("Restore") { $0.setArchived([item.id], false) } }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    $pendingDelete.ask("Delete “\(item.title)”?") { model.edit("Delete Item") { $0.delete(items: [item.id]) } }
                }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .overlay {
            if items.isEmpty { ContentUnavailableView("Nothing Archived", systemImage: "archivebox") }
        }
        .confirmsDelete($pendingDelete)
        .frame(width: 520, height: 380)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

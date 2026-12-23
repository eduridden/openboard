import Foundation

/// The OpenBoard export format, which is also how the app stores its data.
struct BoardFile: Codable {
    /// The format OpenBoard itself reads.
    static let exported = 14
    /// The app's own file. It is higher because of images (15) and the board history (16): an older copy of the app or
    /// its server, still running, would drop them when it saves. Instead it says the file is from a newer OpenBoard and
    /// leaves it alone.
    static let current = 16

    var format = "openboard"
    var version = current
    var exportedAt = now()
    var projects: [Project] = []
    var lanes: [Lane] = []
    var labels: [Tag] = []
    var cycles: [JSONValue] = []
    var modules: [Module] = []
    var tasks: [WorkItem] = []
    var pins: [Pin] = []
    var history: [Change] = []
    /// This app's own addition; OpenBoard ignores it.
    var boardHistory: [BoardChange] = []
    var links: [JSONValue] = []
    var outsideLinks: [JSONValue] = []
    /// This app's own addition; OpenBoard ignores it.
    var retiredNumbers: [String: Int] = [:]
    /// In exports only: each image's file, by the picture's id.
    var imageFiles: [String: Data]?

    init() {}

    enum CodingKeys: String, CodingKey {
        case format, version, projects, lanes, labels, cycles, modules, tasks, pins, history, links
        case exportedAt = "exported_at", outsideLinks = "outside_links", retiredNumbers = "retired_numbers"
        case imageFiles = "image_files", boardHistory = "board_history"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.value(.format, or: "")
        version = try c.value(.version, or: 0)
        guard format == "openboard" else { throw BoardError("This isn't an OpenBoard file.", kind: .damagedFile) }
        guard version <= Self.current else {
            throw BoardError("This file is from a newer OpenBoard (format \(version)).", kind: .newerFormat)
        }
        exportedAt = try c.value(.exportedAt, or: 0)
        projects = try c.decode([Project].self, forKey: .projects)
        tasks = try c.decode([WorkItem].self, forKey: .tasks)
        lanes = try c.value(.lanes, or: [])
        labels = try c.value(.labels, or: [])
        cycles = try c.value(.cycles, or: [])
        modules = try c.value(.modules, or: [])
        pins = try c.value(.pins, or: [])
        history = try c.value(.history, or: [])
        // Files from before format 16 have none.
        boardHistory = try c.value(.boardHistory, or: [])
        links = try c.value(.links, or: [])
        outsideLinks = try c.value(.outsideLinks, or: [])
        retiredNumbers = try c.value(.retiredNumbers, or: [:])
    }
}

/// Why the data file couldn't be loaded, and what to tell the user to do about it.
public struct LoadFailure: Equatable, Sendable {
    public enum Kind: Sendable { case newer, damaged, missing, other }

    public let kind: Kind
    public let message: String
    public let advice: String

    public init(_ error: any Error) {
        kind = switch (error as? BoardError)?.kind {
        case .newerFormat: .newer
        case .damagedFile: .damaged
        case .missingFile: .missing
        default: error is DecodingError ? .damaged : .other
        }
        message = error.localizedDescription
        // Only a damaged file is worth replacing. In the other cases a backup would be older than a good file.
        advice = switch kind {
        case .newer:
            "This board was saved by a newer OpenBoard. The file hasn't been changed. Quit this copy and open the newer one."
        case .damaged:
            "The file hasn't been changed. Put back a copy from the Backups folder, then open OpenBoard again."
        case .missing:
            // The message itself says how to put a backup back and how to start afresh.
            "OpenBoard won't start an empty board over one that was here."
        case .other:
            "The file hasn't been changed."
        }
    }
}

extension Library {
    public init(data: Data) throws {
        try self.init(decoding: data)
        repair()
    }

    /// The file as it is written, before `repair()`. Only for looking at what `repair()` would drop.
    init(decoding data: Data) throws {
        let file = try JSONDecoder().decode(BoardFile.self, from: data)
        projects = file.projects
        lanes = file.lanes
        tags = file.labels
        modules = file.modules
        items = file.tasks
        pins = file.pins
        history = file.history
        boardHistory = file.boardHistory
        cycles = file.cycles
        for link in file.links {
            if let web = WebLink(stored: link), let index = items.firstIndex(where: { $0.id == link["source_item"] }) {
                items[index].links.append(web)
            } else {
                links.append(link)
            }
        }
        outsideLinks = file.outsideLinks
        retiredNumbers = file.retiredNumbers
    }

    /// All of it, or one project.
    func data(only projectID: String? = nil, version: Int = BoardFile.current, images: [String: Data]? = nil) throws -> Data {
        var file = BoardFile()
        file.version = version
        file.imageFiles = images
        let keep = { (id: String?) in projectID == nil || id == projectID }
        file.projects = projects.filter { keep($0.id) }
        file.lanes = lanes.filter { keep($0.projectID) }
        file.labels = tags.filter { keep($0.projectID) }
        file.modules = modules.filter { keep($0.projectID) }
        file.tasks = items.filter { keep($0.projectID) }
        file.pins = pins.filter { keep($0.projectID) }
        file.cycles = cycles.filter { keep($0["project_id"]) }
        file.retiredNumbers = retiredNumbers.filter { keep($0.key) }
        let ids = Set(file.tasks.map(\.id))
        file.history = history.filter { ids.contains($0.itemID) }
        file.boardHistory = boardHistory.filter { keep($0.projectID) }
        file.links = links.filter { ids.contains($0["source_item"] ?? "") && ($0["target_item"].map(ids.contains) ?? true) }
            + file.tasks.flatMap { item in item.links.map { $0.stored(on: item.id) } }
        file.outsideLinks = outsideLinks.filter { ids.contains($0["task_id"] ?? "") }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    /// What `merge` takes from a file: history, links and item pins only about items the file itself holds, and cycles
    /// and retired numbers only of projects it holds, so that it can't write them onto what it doesn't bring.
    var limitedToWhatItHolds: Library {
        let held = Set(items.map(\.id)), heldProjects = Set(projects.map(\.id))
        var result = self
        result.history.removeAll { !held.contains($0.itemID) }
        result.links.removeAll {
            !held.contains($0["source_item"] ?? "") || !($0["target_item"].map(held.contains) ?? true)
        }
        result.outsideLinks.removeAll { !held.contains($0["task_id"] ?? "") }
        result.pins.removeAll { $0.kind == "task" && !held.contains($0.itemID) }
        result.cycles.removeAll { !heldProjects.contains($0["project_id"] ?? "") }
        result.retiredNumbers = retiredNumbers.filter { heldProjects.contains($0.key) }
        return result
    }

    /// Adds another library's content. Things with the same id are replaced by the incoming ones. Board history is only
    /// taken for projects that weren't here yet, so a file can't plant or rewrite a record of one that was. The same
    /// goes for what it says about items it doesn't hold.
    public mutating func merge(_ file: Library) {
        let other = file.limitedToWhatItHolds
        func join<T>(_ mine: [T], _ theirs: [T], _ id: (T) -> String) -> [T] {
            let incoming = Set(theirs.map(id))
            return mine.filter { !incoming.contains(id($0)) } + theirs
        }
        // Incoming projects sit after the ones already here.
        let offset = next(projects.map(\.sortOrder))
        let known = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0.sortOrder) })
        let arriving = other.projects.map { project in
            var project = project
            project.sortOrder = known[project.id] ?? project.sortOrder + offset
            return project
        }
        let theirs = Set(other.projects.map(\.id))
        var recorded = Set(boardHistory.map(\.id))
        boardHistory += other.boardHistory.filter {
            theirs.contains($0.projectID) && known[$0.projectID] == nil && recorded.insert($0.id).inserted
        }
        projects = join(projects, arriving, \.id)
        lanes = join(lanes, other.lanes, \.id)
        tags = join(tags, other.tags, \.id)
        modules = join(modules, other.modules, \.id)
        items = join(items, other.items, \.id)
        pins = join(pins, other.pins, \.id)
        cycles = join(cycles, other.cycles) { $0["id"] ?? "" }
        links = join(links, other.links) { $0["id"] ?? "" }
        outsideLinks = join(outsideLinks, other.outsideLinks) { $0["id"] ?? "" }
        let replaced = Set(other.items.map(\.id))
        history = history.filter { !replaced.contains($0.itemID) } + other.history
        retiredNumbers.merge(other.retiredNumbers, uniquingKeysWith: max)
        repair()
    }

    private static let largestNumber = 1_000_000_000
    /// In the year 9999, the last a date can be written in.
    private static let latestTime: Int64 = 253_402_000_000_000

    /// Fixes what an old or hand-edited file can get wrong, so the rest of the app can rely on it: every project
    /// has a key of its own and a lane, every item is in a lane of its project, and nothing points at a missing thing.
    mutating func repair() {
        func unique<T: Identifiable>(_ list: [T]) -> [T] where T.ID == String {
            var seen = Set<String>()
            return list.filter { seen.insert($0.id).inserted }
        }
        projects = unique(projects)
        let projectIDs = Set(projects.map(\.id))
        lanes = unique(lanes).filter { projectIDs.contains($0.projectID) }
        tags = unique(tags).filter { projectIDs.contains($0.projectID) }
        modules = unique(modules).filter { projectIDs.contains($0.projectID) }
        items = unique(items).filter { projectIDs.contains($0.projectID) }
        pins = unique(pins).filter { projectIDs.contains($0.projectID) }
        boardHistory = unique(boardHistory).filter { projectIDs.contains($0.projectID) }

        // Numbers get added to, and one near the largest there is would crash the app.
        func limit(_ number: inout Int) { number = min(max(number, -Self.largestNumber), Self.largestNumber) }
        for index in projects.indices { limit(&projects[index].sortOrder) }
        for index in lanes.indices { limit(&lanes[index].sortOrder) }
        for index in tags.indices { limit(&tags[index].sortOrder) }
        for index in modules.indices { limit(&modules[index].sortOrder) }
        for index in items.indices { limit(&items[index].sortOrder) }
        for index in pins.indices { limit(&pins[index].sortOrder) }
        for index in items.indices where items[index].number > Self.largestNumber { items[index].number = 0 }
        retiredNumbers = retiredNumbers.filter { $0.value <= Self.largestNumber }
        limitTimes()

        for index in projects.indices {
            let project = projects[index]
            let earlier = projects[..<index]
            if project.key.isEmpty || earlier.contains(where: { $0.key == project.key }) {
                projects[index].key = suggestedKey(for: project.name)
            }
            if !lanes.contains(where: { $0.projectID == project.id }) {
                for (order, status) in Status.allCases.enumerated() {
                    lanes.append(Lane(projectID: project.id, name: status.title, status: status, sortOrder: order))
                }
            }
        }

        let laneByID = Dictionary(uniqueKeysWithValues: lanes.map { ($0.id, $0) })
        let tagProjects = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0.projectID) })
        let moduleProjects = Dictionary(uniqueKeysWithValues: modules.map { ($0.id, $0.projectID) })
        var used: [String: Set<Int>] = [:]
        var highest = Dictionary(items.map { ($0.projectID, $0.number) }, uniquingKeysWith: max)
        for index in items.indices {
            let item = items[index]
            if let lane = laneByID[item.laneID], lane.projectID == item.projectID {
                items[index].status = lane.status
            } else {
                let choices = lanes(in: item.projectID)
                let lane = choices.first { $0.status == item.status } ?? choices[0]
                items[index].laneID = lane.id
                items[index].status = lane.status
            }
            items[index].images.removeAll { !$0.isSafe }
            items[index].tagIDs.removeAll { tagProjects[$0] != item.projectID }
            if let id = item.moduleID, moduleProjects[id] != item.projectID { items[index].moduleID = nil }
            if item.number < 1 || !used[item.projectID, default: []].insert(item.number).inserted {
                let number = max(highest[item.projectID] ?? 0, retiredNumbers[item.projectID] ?? 0, 0) + 1
                highest[item.projectID] = number
                items[index].number = number
                used[item.projectID, default: []].insert(number)
            }
        }
    }

    /// Times get subtracted from now, and one near the smallest there is would crash the app.
    private mutating func limitTimes() {
        func limited(_ time: Int64) -> Int64 { min(max(time, 0), Self.latestTime) }
        for index in projects.indices { projects[index].createdAt = limited(projects[index].createdAt) }
        for index in items.indices {
            items[index].createdAt = limited(items[index].createdAt)
            items[index].completedAt = items[index].completedAt.map(limited)
            items[index].archivedAt = items[index].archivedAt.map(limited)
            for link in items[index].links.indices { items[index].links[link].createdAt = limited(items[index].links[link].createdAt) }
            for image in items[index].images.indices { items[index].images[image].createdAt = limited(items[index].images[image].createdAt) }
        }
        for index in history.indices { history[index].at = limited(history[index].at) }
        for index in boardHistory.indices {
            boardHistory[index].at = limited(boardHistory[index].at)
            guard case .lanes(let old, let new, var changes) = boardHistory[index].content else { continue }
            for change in changes.indices {
                changes[change].before.completedAt = changes[change].before.completedAt.map(limited)
                changes[change].after.completedAt = changes[change].after.completedAt.map(limited)
            }
            boardHistory[index].content = .lanes(old: old, new: new, items: changes)
        }
    }
}

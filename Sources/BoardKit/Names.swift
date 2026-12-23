import Foundation

// Finding things by the names people see. A name that isn't there is refused with the list of real ones.
extension Library {
    public func project(named name: String, archived: Bool = false) throws -> Project {
        func find(_ projects: [Project]) -> Project? {
            projects.first { same($0.key, name) } ?? projects.first { same($0.name, name) }
        }
        let projects = archived ? self.projects.filter(\.archived) : activeProjects
        if let found = find(projects) { return found }
        if let other = find(self.projects) {
            throw BoardError(quoted(other.name) + (archived ? " isn't archived." : " is archived. restore_project brings it back."))
        }
        throw BoardError("There is no project \(name). \(real("Projects", projects.map { "\(quoted($0.key)) (\(quoted($0.name)))" }))")
    }

    public func item(named reference: String) throws -> WorkItem {
        let parts = reference.trimmed.split(separator: "-")
        if parts.count == 2, let number = Int(parts[1]), let project = projects.first(where: { same($0.key, String(parts[0])) }),
           let found = items.first(where: { $0.projectID == project.id && $0.number == number }) {
            return found
        }
        throw BoardError("There is no item \(reference). References look like WEB-12; search_items finds them.")
    }

    /// The lane with that name, else the first one with that status. An item already in a lane of that status stays there.
    public func lane(named name: String, in project: Project, preferring current: String? = nil) throws -> Lane {
        let lanes = lanes(in: project.id)
        if let found = lanes.first(where: { same($0.name, name) }) { return found }
        let matches = lanes.filter { same($0.status.rawValue, name) }
        if let found = matches.first(where: { $0.id == current }) ?? matches.first { return found }
        throw BoardError("\(quoted(project.name)) has no lane \(name). \(real("Lanes", lanes.map { quoted($0.name) }))")
    }

    /// The lane with that name, else every lane with that status. When several projects are being listed, one that has
    /// neither just has no matches; the same goes for labels and modules.
    public func lanes(named name: String, in project: Project, strict: Bool) throws -> Set<String> {
        let lanes = lanes(in: project.id)
        if let found = lanes.first(where: { same($0.name, name) }) { return [found.id] }
        let matches = lanes.filter { same($0.status.rawValue, name) }
        if matches.isEmpty, strict { _ = try lane(named: name, in: project) }
        return Set(matches.map(\.id))
    }

    public func link(named name: String, on item: WorkItem) throws -> WebLink {
        // The address may be given the way the user wrote it, without https://.
        let address = try? WebLink(name).url
        if let found = item.links.first(where: { $0.url == address }) ?? item.links.first(where: { same($0.title, name) }) { return found }
        throw BoardError("\(quoted(reference(item))) has no link \(name). \(real("Links", item.links.map { quoted($0.url.absoluteString) }))")
    }

    public func picture(named name: String, on item: WorkItem) throws -> Picture {
        if let found = item.images.first(where: { same($0.name, name) }) { return found }
        if let number = Int(name), number > 0, item.images.indices.contains(number - 1) { return item.images[number - 1] }
        throw BoardError("\(quoted(reference(item))) has no image \(name). \(real("Images", item.images.map { quoted($0.name) }))")
    }

    public func tag(named name: String, in project: Project, strict: Bool = true) throws -> String? {
        let tags = tags(in: project.id)
        if let found = tags.first(where: { same($0.name, name) }) { return found.id }
        guard strict else { return nil }
        throw BoardError("\(quoted(project.name)) has no label \(name). \(real("Labels", tags.map { quoted($0.name) }))")
    }

    public func module(named name: String, in project: Project, strict: Bool = true) throws -> String? {
        let modules = modules(in: project.id)
        if let found = modules.first(where: { same($0.name, name) }) { return found.id }
        guard strict else { return nil }
        throw BoardError("\(quoted(project.name)) has no module \(name). \(real("Modules", modules.map { quoted($0.name) }))")
    }

    /// The library refuses a second link to one address too, but with the reference as it is stored.
    public func refuseSecondLink(to url: URL, on id: String, except link: String? = nil) throws {
        guard let item = item(id), item.links.contains(where: { $0.url == url && $0.id != link }) else { return }
        throw BoardError("\(quoted(reference(item))) already has the link \(url.absoluteString).")
    }

    /// Refuses a change to an archived item.
    public func refuseIfArchived(_ item: WorkItem) throws {
        guard item.archivedAt != nil else { return }
        throw BoardError("\(quoted(reference(item))) is archived. Bring it back with restore_item first.")
    }
}

/// A name from the board as a refusal holds it, so that one can't pass for the server's own words: on one line, cut,
/// and in quote marks that nothing inside it can close.
public func quoted(_ name: String) -> String {
    // By scalar, so that a mark with an accent on it is changed too, and no name is long for one drawn character.
    var line = BoardChange.shown(name).unicodeScalars.map { quoteMarks.contains($0) ? "'" : $0 }
    if line.count > 80 { line.replaceSubrange(80..., with: ["…"]) }
    return "“\(String(String.UnicodeScalarView(line)))”"
}

private let quoteMarks = Set("\"“”„‟«»＂〝〞〟".unicodeScalars)

private func same(_ a: String, _ b: String) -> Bool { a.trimmed.lowercased() == b.trimmed.lowercased() }

/// The first 20 of the real names, given as the refusal holds them.
private func real(_ what: String, _ entries: [String]) -> String {
    guard !entries.isEmpty else { return "It has none yet." }
    let more = entries.count > 20 ? " and \(entries.count - 20) more" : ""
    return "\(what): \(entries.prefix(20).joined(separator: ", "))\(more)."
}

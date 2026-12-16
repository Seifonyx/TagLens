import Foundation

/// A titled run of photos inside an album.
struct AlbumSection: Codable, Identifiable, Hashable {
    var id: UUID
    var title: String
    var itemIDs: [String]
}

struct TagLensAlbum: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    /// Photos above the first section (or the whole album when it has none). Order is the custom order.
    var itemIDs: [String]
    var sort: ItemSort
    var created: Date
    /// Optional so albums saved by earlier versions still load.
    var sections: [AlbumSection]?

    var sectionList: [AlbumSection] { sections ?? [] }

    /// Every photo in the album, top group first, then each section in order.
    var allIDs: [String] { itemIDs + sectionList.flatMap(\.itemIDs) }

    var count: Int { itemIDs.count + sectionList.reduce(0) { $0 + $1.itemIDs.count } }
}

/// TagLens's own albums, plus the custom order/sort chosen for each #tag view.
@MainActor
final class AlbumStore: ObservableObject {
    @Published private(set) var albums: [TagLensAlbum] = []
    @Published private(set) var tagOrders: [String: [String]] = [:]
    @Published private(set) var tagSorts: [String: ItemSort] = [:]

    private let fileURL: URL

    private struct FileFormat: Codable {
        var version: Int
        var albums: [TagLensAlbum]
        var tagOrders: [String: [String]]
        var tagSorts: [String: ItemSort]
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("TagLens-albums.json")
        load()
    }

    // MARK: Albums

    func album(_ id: UUID) -> TagLensAlbum? { albums.first { $0.id == id } }

    func contains(_ itemID: String) -> Bool { albums.contains { $0.allIDs.contains(itemID) } }

    var allItemIDs: Set<String> {
        var ids = Set<String>()
        for album in albums { ids.formUnion(album.allIDs) }
        return ids
    }

    @discardableResult
    func create(name: String) -> TagLensAlbum {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = TagLensAlbum(id: UUID(), name: trimmed.isEmpty ? "New Album" : trimmed,
                                 itemIDs: [], sort: .custom, created: Date(), sections: nil)
        albums.append(album)
        save()
        return album
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update(id) { $0.name = trimmed }
    }

    /// Returns the item IDs the album held, so their copies can be released.
    @discardableResult
    func delete(_ id: UUID) -> [String] {
        let ids = album(id)?.allIDs ?? []
        albums.removeAll { $0.id == id }
        save()
        return ids
    }

    /// Adds to the end of `section` (nil: the top group). Photos already in the album stay where they are.
    func add(_ ids: [String], to albumID: UUID, section: UUID? = nil) {
        update(albumID) { album in
            let existing = Set(album.allIDs)
            var seen = Set<String>()
            let new = ids.filter { !existing.contains($0) && seen.insert($0).inserted }
            Self.append(new, to: section, in: &album)
        }
    }

    func remove(_ ids: [String], from albumID: UUID) {
        let set = Set(ids)
        update(albumID) { Self.strip(set, from: &$0) }
    }

    func removeEverywhere(_ id: String) {
        for i in albums.indices { Self.strip([id], from: &albums[i]) }
        tagOrders = tagOrders.mapValues { $0.filter { $0 != id } }
        save()
    }

    /// Drag one album onto another's place on the Albums screen.
    func moveAlbum(_ id: UUID, to target: UUID) {
        guard let from = albums.firstIndex(where: { $0.id == id }),
              let to = albums.firstIndex(where: { $0.id == target }), from != to else { return }
        let album = albums.remove(at: from)
        albums.insert(album, at: to)
        save()
    }

    /// Drag a photo onto another photo's place, within a section or across sections.
    func move(_ id: String, to target: String, inAlbum albumID: UUID) {
        update(albumID) { album in
            guard let source = Self.container(of: id, in: album),
                  let destination = Self.container(of: target, in: album) else { return }
            if source == destination {
                Self.withIDs(of: source, in: &album) { $0 = reorder($0, moving: id, to: target) }
            } else {
                Self.withIDs(of: source, in: &album) { $0.removeAll { $0 == id } }
                Self.withIDs(of: destination, in: &album) { ids in
                    let index = ids.firstIndex(of: target) ?? ids.endIndex
                    ids.insert(id, at: index)
                }
            }
        }
    }

    /// Moves photos to the end of a section (nil: the top group).
    func move(_ ids: [String], toSection section: UUID?, inAlbum albumID: UUID) {
        let set = Set(ids)
        update(albumID) { album in
            let ordered = album.allIDs.filter { set.contains($0) }
            Self.strip(set, from: &album)
            Self.append(ordered, to: section, in: &album)
        }
    }

    func setSort(_ sort: ItemSort, for albumID: UUID) {
        update(albumID) { $0.sort = sort }
    }

    /// Switching to custom order starts from whatever order is on screen, section by section.
    func setOrder(_ ids: [String], for albumID: UUID) {
        var rank: [String: Int] = [:]
        for (i, id) in ids.enumerated() where rank[id] == nil { rank[id] = i }
        func ranked(_ list: [String]) -> [String] {
            list.enumerated()
                .sorted { (rank[$0.element] ?? Int.max, $0.offset) < (rank[$1.element] ?? Int.max, $1.offset) }
                .map(\.element)
        }
        update(albumID) { album in
            album.itemIDs = ranked(album.itemIDs)
            if var sections = album.sections {
                for i in sections.indices { sections[i].itemIDs = ranked(sections[i].itemIDs) }
                album.sections = sections
            }
        }
    }

    // MARK: Sections

    @discardableResult
    func addSection(_ title: String, to albumID: UUID) -> UUID {
        let id = UUID()
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        update(albumID) { album in
            var sections = album.sectionList
            sections.append(AlbumSection(id: id, title: trimmed.isEmpty ? "New Section" : trimmed, itemIDs: []))
            album.sections = sections
        }
        return id
    }

    func renameSection(_ sectionID: UUID, to title: String, in albumID: UUID) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update(albumID) { album in
            guard var sections = album.sections, let i = sections.firstIndex(where: { $0.id == sectionID }) else { return }
            sections[i].title = trimmed
            album.sections = sections
        }
    }

    /// `offset`: -1 moves the section up, +1 down.
    func moveSection(_ sectionID: UUID, by offset: Int, in albumID: UUID) {
        update(albumID) { album in
            guard var sections = album.sections, let i = sections.firstIndex(where: { $0.id == sectionID }) else { return }
            let j = i + offset
            guard sections.indices.contains(j) else { return }
            sections.swapAt(i, j)
            album.sections = sections
        }
    }

    /// Deletes the heading only. Its photos join the section above (or the top group).
    func deleteSection(_ sectionID: UUID, in albumID: UUID) {
        update(albumID) { album in
            guard var sections = album.sections, let i = sections.firstIndex(where: { $0.id == sectionID }) else { return }
            let orphans = sections.remove(at: i).itemIDs
            if i > 0 {
                sections[i - 1].itemIDs.append(contentsOf: orphans)
            } else {
                album.itemIDs.append(contentsOf: orphans)
            }
            album.sections = sections.isEmpty ? nil : sections
        }
    }

    // MARK: Helpers

    /// nil: the top group; otherwise a section's id.
    private enum Container: Equatable { case top, section(UUID) }

    private static func container(of id: String, in album: TagLensAlbum) -> Container? {
        if album.itemIDs.contains(id) { return .top }
        if let section = album.sectionList.first(where: { $0.itemIDs.contains(id) }) { return .section(section.id) }
        return nil
    }

    private static func withIDs(of container: Container, in album: inout TagLensAlbum, _ change: (inout [String]) -> Void) {
        switch container {
        case .top:
            change(&album.itemIDs)
        case .section(let sectionID):
            guard var sections = album.sections, let i = sections.firstIndex(where: { $0.id == sectionID }) else { return }
            change(&sections[i].itemIDs)
            album.sections = sections
        }
    }

    private static func append(_ ids: [String], to section: UUID?, in album: inout TagLensAlbum) {
        if let section, album.sectionList.contains(where: { $0.id == section }) {
            withIDs(of: .section(section), in: &album) { $0.append(contentsOf: ids) }
        } else {
            album.itemIDs.append(contentsOf: ids)
        }
    }

    private static func strip(_ ids: Set<String>, from album: inout TagLensAlbum) {
        album.itemIDs.removeAll { ids.contains($0) }
        if var sections = album.sections {
            for i in sections.indices { sections[i].itemIDs.removeAll { ids.contains($0) } }
            album.sections = sections
        }
    }

    private func update(_ id: UUID, _ change: (inout TagLensAlbum) -> Void) {
        guard let i = albums.firstIndex(where: { $0.id == id }) else { return }
        change(&albums[i])
        save()
    }

    // MARK: Tag views

    func sort(forTag tag: String) -> ItemSort { tagSorts[tag] ?? .newest }

    func setSort(_ sort: ItemSort, forTag tag: String) {
        tagSorts[tag] = sort
        save()
    }

    func order(forTag tag: String) -> [String] { tagOrders[tag] ?? [] }

    func setOrder(_ ids: [String], forTag tag: String) {
        tagOrders[tag] = ids
        save()
    }

    func renameTag(_ old: String, to new: String) {
        if let order = tagOrders.removeValue(forKey: old) { tagOrders[new] = (tagOrders[new] ?? []) + order }
        if let sort = tagSorts.removeValue(forKey: old), tagSorts[new] == nil { tagSorts[new] = sort }
        save()
    }

    func forgetTag(_ tag: String) {
        tagOrders[tag] = nil
        tagSorts[tag] = nil
        save()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(FileFormat.self, from: data) else { return }
        albums = file.albums
        tagOrders = file.tagOrders
        tagSorts = file.tagSorts
    }

    private func save() {
        let file = FileFormat(version: 2, albums: albums, tagOrders: tagOrders, tagSorts: tagSorts)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            print("TagLens: failed to save albums: \(error)")
        }
    }
}

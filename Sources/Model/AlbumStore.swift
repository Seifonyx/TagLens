import Foundation

struct TagLensAlbum: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var itemIDs: [String]       // this array *is* the custom order
    var sort: ItemSort
    var created: Date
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

    func contains(_ itemID: String) -> Bool { albums.contains { $0.itemIDs.contains(itemID) } }

    var allItemIDs: Set<String> {
        var ids = Set<String>()
        for album in albums { ids.formUnion(album.itemIDs) }
        return ids
    }

    @discardableResult
    func create(name: String) -> TagLensAlbum {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = TagLensAlbum(id: UUID(), name: trimmed.isEmpty ? "New Album" : trimmed,
                                 itemIDs: [], sort: .custom, created: Date())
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
        let ids = album(id)?.itemIDs ?? []
        albums.removeAll { $0.id == id }
        save()
        return ids
    }

    func add(_ ids: [String], to albumID: UUID) {
        update(albumID) { album in
            let existing = Set(album.itemIDs)
            album.itemIDs.append(contentsOf: ids.filter { !existing.contains($0) })
        }
    }

    func remove(_ ids: [String], from albumID: UUID) {
        let set = Set(ids)
        update(albumID) { $0.itemIDs.removeAll { set.contains($0) } }
    }

    func removeEverywhere(_ id: String) {
        for i in albums.indices { albums[i].itemIDs.removeAll { $0 == id } }
        tagOrders = tagOrders.mapValues { $0.filter { $0 != id } }
        save()
    }

    /// Reorders the albums themselves (the order on the Albums screen).
    func moveAlbums(from source: IndexSet, to destination: Int) {
        albums.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func move(_ id: String, to target: String, inAlbum albumID: UUID) {
        update(albumID) { $0.itemIDs = reorder($0.itemIDs, moving: id, to: target) }
    }

    func setSort(_ sort: ItemSort, for albumID: UUID) {
        update(albumID) { $0.sort = sort }
    }

    /// Switching to custom order starts from whatever order is on screen.
    func setOrder(_ ids: [String], for albumID: UUID) {
        update(albumID) { album in
            let current = Set(album.itemIDs)
            let visible = ids.filter { current.contains($0) }
            let missing = album.itemIDs.filter { !Set(visible).contains($0) }
            album.itemIDs = visible + missing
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
        let file = FileFormat(version: 1, albums: albums, tagOrders: tagOrders, tagSorts: tagSorts)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            print("TagLens: failed to save albums: \(error)")
        }
    }
}

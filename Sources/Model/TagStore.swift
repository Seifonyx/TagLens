import Foundation

/// Hashtags per photo, keyed by the PHAsset localIdentifier and saved as JSON in Documents.
@MainActor
final class TagStore: ObservableObject {
    @Published private(set) var map: [String: Set<String>] = [:]

    let fileURL: URL

    private struct FileFormat: Codable {
        var version: Int
        var tags: [String: [String]]
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("TagLens-tags.json")
        load()
    }

    // MARK: Reading

    func tagSet(for id: String) -> Set<String> { map[id] ?? [] }

    func tags(for id: String) -> [String] { tagSet(for: id).sorted() }

    func hasTags(_ id: String) -> Bool { !(map[id]?.isEmpty ?? true) }

    var allTagNames: [String] {
        var names = Set<String>()
        for set in map.values { names.formUnion(set) }
        return names.sorted()
    }

    var isEmpty: Bool { map.isEmpty }

    // MARK: Writing

    func add(_ tags: [String], to ids: [String]) {
        guard !tags.isEmpty, !ids.isEmpty else { return }
        for id in ids { map[id, default: []].formUnion(tags) }
        save()
    }

    func remove(_ tag: String, from ids: [String]) {
        for id in ids {
            map[id]?.remove(tag)
            if map[id]?.isEmpty == true { map[id] = nil }
        }
        save()
    }

    /// Renaming onto an existing tag merges the two.
    func rename(_ old: String, to raw: String) {
        guard let new = Self.normalize(raw), new != old else { return }
        for (id, set) in map where set.contains(old) {
            var updated = set
            updated.remove(old)
            updated.insert(new)
            map[id] = updated
        }
        save()
    }

    func clear(_ id: String) {
        guard map[id] != nil else { return }
        map[id] = nil
        save()
    }

    func deleteTag(_ tag: String) {
        for id in Array(map.keys) {
            map[id]?.remove(tag)
            if map[id]?.isEmpty == true { map[id] = nil }
        }
        save()
    }

    // MARK: Parsing

    /// "#Beach sunset, #NYC_2024" -> ["beach", "sunset", "nyc_2024"]
    static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        return text
            .split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" })
            .compactMap { normalize(String($0)) }
            .filter { seen.insert($0).inserted }
    }

    static func normalize(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let cleaned = trimmed.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return cleaned.isEmpty ? nil : String(cleaned.prefix(40))
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(FileFormat.self, from: data) else { return }
        map = file.tags.mapValues { Set($0) }
    }

    private func save() {
        let file = FileFormat(version: 1, tags: map.mapValues { $0.sorted() })
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(file).write(to: fileURL, options: .atomic)
        } catch {
            print("TagLens: failed to save tags: \(error)")
        }
    }

    /// Merges a previously exported backup into the current tags.
    func importBackup(from url: URL) throws -> Int {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(FileFormat.self, from: data)
        for (id, tags) in file.tags {
            let clean = tags.compactMap(Self.normalize)
            if !clean.isEmpty { map[id, default: []].formUnion(clean) }
        }
        save()
        return file.tags.count
    }
}

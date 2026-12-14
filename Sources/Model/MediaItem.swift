import Photos
import CoreLocation

/// A photo or video TagLens keeps its own copy of (so it survives deletion from Photos).
struct KeptItem: Codable, Identifiable, Hashable {
    let id: String              // same as the original PHAsset localIdentifier
    var fileName: String
    var isVideo: Bool
    var creationDate: Date?
    var pixelWidth: Int
    var pixelHeight: Int
    var duration: Double
    var latitude: Double?
    var longitude: Double?
    var manual: Bool            // kept with "Keep in TagLens" (not only because it's in an album)
    var keptAt: Date

    var location: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }
}

/// Anything TagLens can show: a live Photos asset, or a copy that only TagLens still has.
enum MediaItem: Identifiable {
    case asset(PHAsset)
    case kept(KeptItem)

    var id: String {
        switch self {
        case .asset(let a): return a.localIdentifier
        case .kept(let k): return k.id
        }
    }

    var asset: PHAsset? {
        if case .asset(let a) = self { return a }
        return nil
    }

    var keptItem: KeptItem? {
        if case .kept(let k) = self { return k }
        return nil
    }

    var creationDate: Date? {
        switch self {
        case .asset(let a): return a.creationDate
        case .kept(let k): return k.creationDate
        }
    }

    var isVideo: Bool {
        switch self {
        case .asset(let a): return a.mediaType == .video
        case .kept(let k): return k.isVideo
        }
    }

    var duration: TimeInterval {
        switch self {
        case .asset(let a): return a.duration
        case .kept(let k): return k.duration
        }
    }

    var isFavorite: Bool { asset?.isFavorite ?? false }

    var pixelWidth: Int {
        switch self {
        case .asset(let a): return a.pixelWidth
        case .kept(let k): return k.pixelWidth
        }
    }

    var pixelHeight: Int {
        switch self {
        case .asset(let a): return a.pixelHeight
        case .kept(let k): return k.pixelHeight
        }
    }

    var location: CLLocation? {
        switch self {
        case .asset(let a): return a.location
        case .kept(let k): return k.location
        }
    }

    var isScreenshot: Bool { asset?.mediaSubtypes.contains(.photoScreenshot) ?? false }
}

enum ItemSort: String, Codable, CaseIterable, Identifiable {
    case custom, newest, oldest
    var id: String { rawValue }

    var title: String {
        switch self {
        case .custom: return "Custom Order"
        case .newest: return "Newest First"
        case .oldest: return "Oldest First"
        }
    }

    var icon: String {
        switch self {
        case .custom: return "hand.draw"
        case .newest: return "arrow.down"
        case .oldest: return "arrow.up"
        }
    }
}

extension Array where Element == MediaItem {
    func sortedByDate(newestFirst: Bool) -> [MediaItem] {
        sorted {
            let a = $0.creationDate ?? .distantPast
            let b = $1.creationDate ?? .distantPast
            return newestFirst ? a > b : a < b
        }
    }

    /// Items in `order` first (in that order), then anything else newest first.
    func ordered(by order: [String]) -> [MediaItem] {
        var byID: [String: MediaItem] = [:]
        for item in self { byID[item.id] = item }
        var result: [MediaItem] = []
        var used = Set<String>()
        for id in order {
            if let item = byID[id], used.insert(id).inserted { result.append(item) }
        }
        let rest = filter { !used.contains($0.id) }.sortedByDate(newestFirst: true)
        return result + rest
    }
}

/// Moves `id` to where `target` is (drag-and-drop semantics).
func reorder(_ ids: [String], moving id: String, to target: String) -> [String] {
    var ids = ids
    guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target), from != to else { return ids }
    let element = ids.remove(at: from)
    ids.insert(element, at: to)
    return ids
}

/// Turns stored IDs into something displayable: the live Photos asset if it still exists,
/// otherwise the copy TagLens kept.
@MainActor
enum Resolver {
    static func item(_ id: String, library: PhotoLibrary, kept: KeptStore) -> MediaItem? {
        if let asset = library.asset(id: id) { return .asset(asset) }
        if let copy = kept.item(id) { return .kept(copy) }
        return nil
    }

    static func items(_ ids: [String], library: PhotoLibrary, kept: KeptStore) -> [MediaItem] {
        ids.compactMap { item($0, library: library, kept: kept) }
    }
}

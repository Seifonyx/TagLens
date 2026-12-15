import Foundation
import Photos
import UIKit
import ImageIO

/// Copies of photos/videos stored inside TagLens (Documents/Kept/<id>/<original file>).
@MainActor
final class KeptStore: ObservableObject {
    @Published private(set) var items: [String: KeptItem] = [:]
    @Published private(set) var inProgress: Set<String> = []
    @Published var lastError: String?

    let root: URL
    private let indexURL: URL
    private let thumbCache = NSCache<NSString, UIImage>()
    private static let thumbName = ".taglens-thumb.jpg"

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Kept", isDirectory: true)
        indexURL = root.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        load()
    }

    // MARK: Reading

    func item(_ id: String) -> KeptItem? { items[id] }
    func isKept(_ id: String) -> Bool { items[id] != nil }

    var sortedItems: [KeptItem] {
        items.values.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
    }

    func folderURL(for id: String) -> URL {
        let safe = id.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return root.appendingPathComponent(safe, isDirectory: true)
    }

    func fileURL(for item: KeptItem) -> URL {
        folderURL(for: item.id).appendingPathComponent(item.fileName)
    }

    func thumbnail(for id: String) -> UIImage? {
        if let cached = thumbCache.object(forKey: id as NSString) { return cached }
        let url = folderURL(for: id).appendingPathComponent(Self.thumbName)
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        thumbCache.setObject(image, forKey: id as NSString)
        return image
    }

    func totalBytes() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    nonisolated static func downsample(_ url: URL, maxPixel: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    // MARK: Keeping

    /// Copies the original files of `assets` into TagLens. Already-kept items are skipped.
    func keep(_ assets: [PHAsset], manual: Bool, library: PhotoLibrary) async {
        for asset in assets {
            let id = asset.localIdentifier
            if var existing = items[id] {
                if manual && !existing.manual {
                    existing.manual = true
                    items[id] = existing
                    save()
                }
                continue
            }
            guard !inProgress.contains(id) else { continue }
            inProgress.insert(id)
            do {
                try await keepOne(asset, manual: manual, library: library)
            } catch {
                lastError = "Couldn’t keep a copy of a photo: \(error.localizedDescription)"
            }
            inProgress.remove(id)
        }
    }

    private func keepOne(_ asset: PHAsset, manual: Bool, library: PhotoLibrary) async throws {
        let id = asset.localIdentifier
        guard let resource = PhotoLibrary.primaryResource(for: asset) else { throw ExportError.noResource }
        let folder = folderURL(for: id)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var fileName = resource.originalFilename
        if fileName == Self.thumbName || fileName.isEmpty { fileName = "original" }
        try await PhotoLibrary.writeResource(resource, to: folder.appendingPathComponent(fileName))

        if let thumb = await library.thumbnail(for: asset, side: 400),
           let data = thumb.jpegData(compressionQuality: 0.8) {
            try? data.write(to: folder.appendingPathComponent(Self.thumbName))
        }

        let coordinate = asset.location?.coordinate
        items[id] = KeptItem(id: id,
                             fileName: fileName,
                             isVideo: asset.mediaType == .video,
                             creationDate: asset.creationDate,
                             pixelWidth: asset.pixelWidth,
                             pixelHeight: asset.pixelHeight,
                             duration: asset.duration,
                             latitude: coordinate?.latitude,
                             longitude: coordinate?.longitude,
                             manual: manual,
                             keptAt: Date())
        save()
    }

    /// "Delete from Photos, keep in TagLens": copies first, confirms each copy exists, and only then
    /// deletes those originals from Photos. Anything that failed to copy stays in Photos.
    @discardableResult
    func moveOutOfPhotos(_ assets: [PHAsset], library: PhotoLibrary) async -> Bool {
        await keep(assets, manual: true, library: library)
        let safe = assets.filter { isKept($0.localIdentifier) }
        if safe.count < assets.count {
            lastError = "\(assets.count - safe.count) item(s) couldn’t be copied into TagLens, so they were left in Photos."
        }
        guard !safe.isEmpty else { return false }
        return await withCheckedContinuation { continuation in
            library.delete(safe) { continuation.resume(returning: $0) }
        }
    }

    /// Screenshot mode only: stores a synthetic image as a TagLens-only copy.
    func addDemo(id: String, image: UIImage, date: Date) {
        let folder = folderURL(for: id)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        try? data.write(to: folder.appendingPathComponent("demo.jpg"))
        try? data.write(to: folder.appendingPathComponent(Self.thumbName))
        items[id] = KeptItem(id: id, fileName: "demo.jpg", isVideo: false, creationDate: date,
                             pixelWidth: Int(image.size.width), pixelHeight: Int(image.size.height),
                             duration: 0, latitude: nil, longitude: nil, manual: false, keptAt: Date())
        save()
    }

    func removeCopy(_ id: String) {
        try? FileManager.default.removeItem(at: folderURL(for: id))
        thumbCache.removeObject(forKey: id as NSString)
        items[id] = nil
        save()
    }

    /// Drops copies that are no longer needed: not kept by hand, in no TagLens album,
    /// and still in the Photos library (copies of deleted photos are never thrown away).
    func releaseIfUnused(_ ids: [String], albums: AlbumStore, library: PhotoLibrary) {
        for id in ids {
            guard let item = items[id], !item.manual, !albums.contains(id), library.asset(id: id) != nil else { continue }
            removeCopy(id)
        }
    }

    func setManual(_ value: Bool, for id: String) {
        guard var item = items[id] else { return }
        item.manual = value
        items[id] = item
        save()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([KeptItem].self, from: data) else { return }
        items = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(Array(items.values)).write(to: indexURL, options: .atomic)
        } catch {
            print("TagLens: failed to save kept index: \(error)")
        }
    }
}

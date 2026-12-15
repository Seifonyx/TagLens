import Photos
import PhotosUI
import UIKit
import AVFoundation
import ImageIO

struct Album: Identifiable {
    let id: String
    let title: String
    let count: Int
    let keyAsset: PHAsset?
    let collection: PHAssetCollection
    let isSmart: Bool
}

enum AssetFilter: String, CaseIterable, Identifiable {
    case all = "All Items"
    case photos = "Photos"
    case videos = "Videos"
    case favorites = "Favorites"
    case screenshots = "Screenshots"
    case tagged = "Tagged"
    case untagged = "Untagged"
    case kept = "Kept in TagLens"

    var id: String { rawValue }

    var short: String {
        switch self {
        case .all: return "All"
        case .kept: return "Kept"
        default: return rawValue
        }
    }

    var icon: String {
        switch self {
        case .all: return "photo.on.rectangle"
        case .photos: return "photo"
        case .videos: return "video"
        case .favorites: return "heart"
        case .screenshots: return "camera.viewfinder"
        case .tagged: return "number"
        case .untagged: return "questionmark.square.dashed"
        case .kept: return "archivebox"
        }
    }
}

struct ExifSummary {
    var make: String?
    var model: String?
    var lens: String?
    var focalLength: Double?
    var focal35: Int?
    var aperture: Double?
    var exposure: Double?
    var iso: Int?

    init() {}

    init?(source: CGImageSource) {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else { return nil }
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
        make = (tiff[kCGImagePropertyTIFFMake as String] as? String)?.trimmingCharacters(in: .whitespaces)
        model = (tiff[kCGImagePropertyTIFFModel as String] as? String)?.trimmingCharacters(in: .whitespaces)
        lens = exif[kCGImagePropertyExifLensModel as String] as? String
        focalLength = exif[kCGImagePropertyExifFocalLength as String] as? Double
        focal35 = exif[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? Int
        aperture = exif[kCGImagePropertyExifFNumber as String] as? Double
        exposure = exif[kCGImagePropertyExifExposureTime as String] as? Double
        iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Int])?.first
    }

    init?(fileURL: URL) {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        self.init(source: source)
    }

    var camera: String? {
        switch (make, model) {
        case let (make?, model?): return model.hasPrefix(make) ? model : "\(make) \(model)"
        case let (nil, model?): return model
        case let (make?, nil): return make
        default: return nil
        }
    }

    var settingsLine: String? {
        var parts: [String] = []
        if let focal35 { parts.append("\(focal35) mm") } else if let focalLength { parts.append(String(format: "%.0f mm", focalLength)) }
        if let aperture { parts.append(String(format: "ƒ/%.1f", aperture)) }
        if let exposure {
            parts.append(exposure < 1 ? "1/\(Int((1 / exposure).rounded())) s" : String(format: "%.1f s", exposure))
        }
        if let iso { parts.append("ISO \(iso)") }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }
}

enum ExportError: LocalizedError {
    case noResource
    var errorDescription: String? { "This item has no file that can be shared." }
}

@MainActor
final class PhotoLibrary: NSObject, ObservableObject {
    @Published private(set) var status: PHAuthorizationStatus
    @Published private(set) var assets: [PHAsset] = []
    @Published private(set) var albums: [Album] = []
    @Published private(set) var revision = 0

    let imageManager = PHCachingImageManager()
    private var byID: [String: PHAsset] = [:]
    private var reloadTask: Task<Void, Never>?

    /// CI screenshot mode runs without Photos access (iOS 18 simulators can't pre-grant it).
    static let demoMode = UserDefaults.standard.bool(forKey: "TagLensDemo")

    var isAuthorized: Bool { Self.demoMode || status == .authorized || status == .limited }

    override init() {
        status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        super.init()
        if Self.demoMode { return }
        PHPhotoLibrary.shared().register(self)
        if isAuthorized { reload() }
    }

    func requestAccess() async {
        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if isAuthorized { reload() }
    }

    func reload() {
        let all = Self.fetch(in: nil)
        assets = all
        byID = Dictionary(all.map { ($0.localIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        albums = Self.loadAlbums()
        revision += 1
    }

    fileprivate func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            reload()
        }
    }

    func asset(id: String) -> PHAsset? { byID[id] }

    func assets(in collection: PHAssetCollection) -> [PHAsset] { Self.fetch(in: collection) }

    // MARK: Fetching

    private static func fetch(in collection: PHAssetCollection?) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result: PHFetchResult<PHAsset>
        if let collection {
            result = PHAsset.fetchAssets(in: collection, options: options)
        } else {
            result = PHAsset.fetchAssets(with: options)
        }
        var out: [PHAsset] = []
        out.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in out.append(asset) }
        return out
    }

    private static func loadAlbums() -> [Album] {
        var out: [Album] = []
        let smartTypes: [PHAssetCollectionSubtype] = [
            .smartAlbumFavorites, .smartAlbumRecentlyAdded, .smartAlbumVideos, .smartAlbumSelfPortraits,
            .smartAlbumLivePhotos, .smartAlbumPanoramas, .smartAlbumScreenshots, .smartAlbumDepthEffect,
            .smartAlbumBursts, .smartAlbumSlomoVideos, .smartAlbumTimelapses, .smartAlbumAnimated,
            .smartAlbumLongExposures, .smartAlbumRAW,
        ]
        for type in smartTypes {
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: type, options: nil)
                .enumerateObjects { collection, _, _ in
                    if let album = makeAlbum(collection, smart: true) { out.append(album) }
                }
        }
        var user: [Album] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            .enumerateObjects { collection, _, _ in
                if let album = makeAlbum(collection, smart: false) { user.append(album) }
            }
        user.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        return out + user
    }

    private static func makeAlbum(_ collection: PHAssetCollection, smart: Bool) -> Album? {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(in: collection, options: options)
        guard result.count > 0 else { return nil }
        return Album(id: collection.localIdentifier,
                     title: collection.localizedTitle ?? "Untitled",
                     count: result.count,
                     keyAsset: result.firstObject,
                     collection: collection,
                     isSmart: smart)
    }

    // MARK: Changes

    func setFavorite(_ value: Bool, for assets: [PHAsset]) {
        PHPhotoLibrary.shared().performChanges({
            for asset in assets { PHAssetChangeRequest(for: asset).isFavorite = value }
        }, completionHandler: nil)
    }

    /// iOS shows its own confirmation dialog before anything is deleted.
    func delete(_ assets: [PHAsset], completion: @escaping (Bool) -> Void = { _ in }) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }, completionHandler: { success, _ in
            DispatchQueue.main.async { completion(success) }
        })
    }

    func presentLimitedPicker() {
        let root = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .first
        guard var top = root else { return }
        while let presented = top.presentedViewController { top = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }

    // MARK: Media loading

    @discardableResult
    func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode,
                      fast: Bool = false, handler: @escaping (UIImage) -> Void) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .opportunistic
        options.resizeMode = fast ? .fast : .exact
        return imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: contentMode,
                                         options: options) { image, _ in
            guard let image else { return }
            if Thread.isMainThread {
                handler(image)
            } else {
                DispatchQueue.main.async { handler(image) }
            }
        }
    }

    func requestPlayer(for asset: PHAsset, handler: @escaping (AVPlayer) -> Void) {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic
        imageManager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
            guard let item else { return }
            DispatchQueue.main.async { handler(AVPlayer(playerItem: item)) }
        }
    }

    func exif(for asset: PHAsset) async -> ExifSummary? {
        guard asset.mediaType == .image else { return nil }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        return await withCheckedContinuation { continuation in
            imageManager.requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: ExifSummary(source: source))
            }
        }
    }

    /// One good-quality image (handler called once), used for kept-copy thumbnails.
    func thumbnail(for asset: PHAsset, side: CGFloat) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        return await withCheckedContinuation { continuation in
            imageManager.requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                      contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    nonisolated static func writeResource(_ resource: PHAssetResource, to url: URL) async throws {
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHAssetResourceManager.default().writeData(for: resource, toFile: url, options: options) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    nonisolated static func primaryResource(for asset: PHAsset) -> PHAssetResource? {
        let resources = PHAssetResource.assetResources(for: asset)
        let preferred: [PHAssetResourceType] = [.fullSizePhoto, .photo, .fullSizeVideo, .video]
        for type in preferred {
            if let match = resources.first(where: { $0.type == type }) { return match }
        }
        return resources.first
    }

    /// Writes the original (or edited) file to a temp folder so it can be shared with its real name.
    func exportFile(for asset: PHAsset) async throws -> URL {
        guard let resource = Self.primaryResource(for: asset) else { throw ExportError.noResource }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(resource.originalFilename)
        try await Self.writeResource(resource, to: url)
        return url
    }
}

extension PhotoLibrary: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in self?.scheduleReload() }
    }
}

enum Format {
    static func day(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .omitted) ?? "Unknown date"
    }

    static func time(_ date: Date?) -> String {
        date?.formatted(date: .omitted, time: .shortened) ?? ""
    }

    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func bytes(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
}

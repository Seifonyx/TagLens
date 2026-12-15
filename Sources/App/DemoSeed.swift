import Foundation
import Photos

/// Screenshot support for CI only: launched with `-TagLensDemo YES`, fills an empty install with
/// synthetic albums and tags built from whatever photos the simulator has. Never runs otherwise.
@MainActor
enum DemoSeed {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "TagLensDemo") }

    /// `-TagLensTab 0|1|2` picks the first tab for a screenshot.
    static var initialTab: Int? {
        UserDefaults.standard.object(forKey: "TagLensTab") == nil ? nil : UserDefaults.standard.integer(forKey: "TagLensTab")
    }

    static func seedIfNeeded(library: PhotoLibrary, tags: TagStore, albums: AlbumStore, kept: KeptStore) async {
        guard isOn, albums.albums.isEmpty, library.assets.count >= 6 else { return }
        let ids = library.assets.map(\.localIdentifier)
        func slice(_ from: Int, _ count: Int) -> [String] {
            Array(ids.dropFirst(from % ids.count).prefix(count))
        }
        let japan = albums.create(name: "Japan '25")
        albums.add(slice(0, 14), to: japan.id)
        let family = albums.create(name: "Family")
        albums.add(slice(4, 9), to: family.id)
        let receipts = albums.create(name: "Receipts")
        albums.add(slice(10, 3), to: receipts.id)

        tags.add(["travel", "japan"], to: slice(0, 14))
        tags.add(["food"], to: slice(2, 5))
        tags.add(["family"], to: slice(4, 9))
        tags.add(["receipts"], to: slice(10, 3))
        tags.add(["sunset"], to: slice(6, 4))

        let assets = albums.allItemIDs.compactMap { library.asset(id: $0) }
        await kept.keep(assets, manual: false, library: library)
    }
}

import SwiftUI

/// Everything carrying one tag (or nothing, when `tag` is nil), with its own sort / custom order.
struct TagGridScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore

    let tag: String?

    var body: some View {
        let items = self.items
        MediaGridView(items: items,
                      emptyTitle: tag == nil ? "All tagged" : "No photos",
                      emptyMessage: tag == nil ? "Every item has at least one tag." : "",
                      onMove: moveHandler(current: items))
            .navigationTitle(tag.map { "#" + $0 } ?? "Untagged")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if let tag { sortMenu(tag, items: items) }
                }
            }
    }

    private var items: [MediaItem] {
        guard let tag else {
            return library.assets
                .filter { !tagStore.hasTags($0.localIdentifier) }
                .map(MediaItem.asset)
        }
        let ids = tagStore.map.compactMap { $0.value.contains(tag) ? $0.key : nil }
        let resolved = Resolver.items(ids, library: library, kept: kept)
        switch albums.sort(forTag: tag) {
        case .custom: return resolved.ordered(by: albums.order(forTag: tag))
        case .newest: return resolved.sortedByDate(newestFirst: true)
        case .oldest: return resolved.sortedByDate(newestFirst: false)
        }
    }

    /// Dragging always works; the first drag switches a date-sorted tag to your own order.
    private func moveHandler(current: [MediaItem]) -> ((String, String) -> Void)? {
        guard let tag else { return nil }
        let store = albums
        let ids = current.map(\.id)
        return { from, to in
            if store.sort(forTag: tag) != .custom {
                store.setOrder(ids, forTag: tag)
                store.setSort(.custom, forTag: tag)
            }
            // Always reorder the latest saved order so consecutive drags build on each other.
            let saved = store.order(forTag: tag)
            let savedSet = Set(saved)
            let base = saved + ids.filter { !savedSet.contains($0) }
            store.setOrder(reorder(base, moving: from, to: to), forTag: tag)
        }
    }

    private func sortMenu(_ tag: String, items: [MediaItem]) -> some View {
        Menu {
            Picker("Sort", selection: Binding(get: { albums.sort(forTag: tag) }, set: { newSort in
                if newSort == .custom { albums.setOrder(items.map(\.id), forTag: tag) }
                albums.setSort(newSort, forTag: tag)
            })) {
                ForEach(ItemSort.allCases) { sort in
                    Label(sort.title, systemImage: sort.icon).tag(sort)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort")
    }
}

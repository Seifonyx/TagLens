import SwiftUI

/// Everything carrying one tag (or nothing, when `tag` is nil), with its own sort / custom order.
struct TagGridScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore

    let tag: String?
    @State private var reordering = false

    var body: some View {
        let items = self.items
        MediaGridView(items: items,
                      emptyTitle: tag == nil ? "All tagged" : "No photos",
                      emptyMessage: tag == nil ? "Every item has at least one tag." : "",
                      onMove: moveHandler(current: items),
                      edgeLeading: (tag.map { "#" + $0 } ?? "Untagged") + " · " + EdgeFormat.frames(items.count),
                      showFrameNumbers: tag.map { albums.sort(forTag: $0) == .custom } ?? false)
            .navigationTitle(tag.map { "#" + $0 } ?? "Untagged")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if let tag {
                        if reordering {
                            Button("Done") { reordering = false }.bold()
                        } else {
                            if items.count > 1 {
                                Button("Arrange") { startArranging(tag, items: items) }
                            }
                            sortMenu(tag, items: items)
                        }
                    }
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

    private func moveHandler(current: [MediaItem]) -> ((String, String) -> Void)? {
        guard reordering, let tag else { return nil }
        let store = albums
        let ids = current.map(\.id)
        return { from, to in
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

    private func startArranging(_ tag: String, items: [MediaItem]) {
        if albums.sort(forTag: tag) != .custom {
            albums.setOrder(items.map(\.id), forTag: tag)
            albums.setSort(.custom, forTag: tag)
        }
        reordering = true
    }
}

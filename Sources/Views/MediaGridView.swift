import SwiftUI
import Photos
import UniformTypeIdentifiers

struct AlbumTargets: Identifiable {
    let id = UUID()
    let ids: [String]
}

/// Reusable grid: multi-select, batch actions, full-screen viewer, and drag-to-reorder
/// (when `onMove` is set).
struct MediaGridView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore

    let items: [MediaItem]
    var emptyTitle = "No Photos"
    var emptyMessage = ""
    /// Set when showing a TagLens album, to offer "Remove from Album".
    var albumID: UUID? = nil
    /// Non-nil turns on reorder mode: (dragged id, id it was dropped onto).
    var onMove: ((String, String) -> Void)? = nil

    @AppStorage("gridColumns") private var columnCount = 4
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var viewer: ViewerContext?
    @State private var tagTargets: TagTargets?
    @State private var albumTargets: AlbumTargets?
    @State private var dragging: String?
    @State private var pendingPermanentDelete: [String] = []

    private var reordering: Bool { onMove != nil }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columnCount), spacing: 2) {
                ForEach(items) { item in
                    cell(item)
                }
            }
            if !items.isEmpty {
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 20)
            }
        }
        .simultaneousGesture(
            MagnificationGesture().onEnded { scale in
                withAnimation(.spring(response: 0.3)) {
                    if scale > 1.25 { columnCount = max(2, columnCount - 1) }
                    if scale < 0.8 { columnCount = min(7, columnCount + 1) }
                }
            }
        )
        .overlay {
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 44))
                        .foregroundStyle(.secondary)
                    Text(emptyTitle).font(.title3.bold())
                    if !emptyMessage.isEmpty {
                        Text(emptyMessage)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(32)
            }
        }
        .safeAreaInset(edge: .top) {
            if reordering {
                Label("Touch and hold a photo, then drag it to a new spot", systemImage: "hand.draw")
                    .font(.footnote.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(.bar)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selecting && !reordering { selectionBar }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if !reordering {
                    Button(selecting ? "Done" : "Select") {
                        withAnimation {
                            selecting.toggle()
                            selection.removeAll()
                        }
                    }
                    .disabled(items.isEmpty && !selecting)
                }
            }
        }
        .onChange(of: reordering) { on in
            if on {
                selecting = false
                selection.removeAll()
            }
            dragging = nil
        }
        .fullScreenCover(item: $viewer) { context in
            PhotoViewer(context: context).withStores(library, tagStore, kept, albums)
        }
        .sheet(item: $tagTargets) { targets in
            TagEditorView(ids: targets.ids).environmentObject(tagStore)
        }
        .sheet(item: $albumTargets) { targets in
            AddToAlbumSheet(ids: targets.ids).withStores(library, tagStore, kept, albums)
        }
        .confirmationDialog("Delete permanently?",
                            isPresented: Binding(get: { !pendingPermanentDelete.isEmpty },
                                                 set: { if !$0 { pendingPermanentDelete = [] } }),
                            titleVisibility: .visible) {
            Button("Delete \(pendingPermanentDelete.count) Item\(pendingPermanentDelete.count == 1 ? "" : "s")", role: .destructive) {
                deletePermanently(pendingPermanentDelete)
            }
        } message: {
            Text("These items are no longer in your Photos library. TagLens has the only copy, so this can’t be undone.")
        }
    }

    // MARK: Cell

    @ViewBuilder
    private func cell(_ item: MediaItem) -> some View {
        let id = item.id
        let isSelected = selection.contains(id)
        let base = MediaThumbnail(item: item, pixelSize: columnCount <= 3 ? 420 : 300)
            .overlay(alignment: .bottom) { badges(for: item) }
            .overlay(alignment: .topTrailing) {
                if selecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.brand)
                        .font(.title3)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .padding(5)
                } else if tagStore.hasTags(id) {
                    Image(systemName: "number")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(Circle().fill(Color.brand.opacity(0.9)))
                        .padding(5)
                }
            }
            .overlay {
                if selecting && isSelected { Color.white.opacity(0.25) }
            }

        if let onMove {
            base
                .opacity(dragging == id ? 0.35 : 1)
                .onDrag {
                    dragging = id
                    return NSItemProvider(object: id as NSString)
                }
                .onDrop(of: [UTType.text], delegate: ReorderDropDelegate(targetID: id, dragging: $dragging, onMove: onMove))
        } else {
            base
                .onTapGesture {
                    if selecting {
                        if isSelected { selection.remove(id) } else { selection.insert(id) }
                    } else {
                        viewer = ViewerContext(items: items, startID: id, albumID: albumID)
                    }
                }
                .contextMenu { contextMenu(for: item) }
        }
    }

    private func badges(for item: MediaItem) -> some View {
        HStack(spacing: 4) {
            if item.isFavorite { Image(systemName: "heart.fill") }
            if kept.isKept(item.id) { Image(systemName: "archivebox.fill") }
            if kept.inProgress.contains(item.id) { ProgressView().controlSize(.mini).tint(.white) }
            Spacer(minLength: 0)
            if item.isVideo { Text(Format.duration(item.duration)) }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.6), radius: 2)
        .padding(5)
    }

    @ViewBuilder
    private func contextMenu(for item: MediaItem) -> some View {
        let id = item.id
        Button { tagTargets = TagTargets(ids: [id]) } label: { Label("Edit Tags", systemImage: "number") }
        Button { albumTargets = AlbumTargets(ids: [id]) } label: {
            Label("Add to Album…", systemImage: "rectangle.stack.badge.plus")
        }
        if let asset = item.asset {
            if !kept.isKept(id) {
                Button { keep([asset]) } label: { Label("Keep in TagLens", systemImage: "archivebox") }
            }
            Button { library.setFavorite(!asset.isFavorite, for: [asset]) } label: {
                Label(asset.isFavorite ? "Unfavorite" : "Favorite", systemImage: asset.isFavorite ? "heart.slash" : "heart")
            }
        }
        if albumID != nil {
            Button { removeFromAlbum([id]) } label: { Label("Remove from Album", systemImage: "rectangle.stack.badge.minus") }
        }
        Divider()
        if let asset = item.asset {
            Button(role: .destructive) { library.delete([asset]) } label: {
                Label(kept.isKept(id) ? "Delete from Photos (Keep Copy)" : "Delete from Photos", systemImage: "trash")
            }
        } else {
            Button(role: .destructive) { pendingPermanentDelete = [id] } label: {
                Label("Delete Permanently", systemImage: "trash")
            }
        }
    }

    // MARK: Selection bar

    private var selectedItems: [MediaItem] { items.filter { selection.contains($0.id) } }

    private var selectionBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 22) {
                Button { tagTargets = TagTargets(ids: Array(selection)) } label: { Image(systemName: "number") }
                Button { albumTargets = AlbumTargets(ids: Array(selection)) } label: {
                    Image(systemName: "rectangle.stack.badge.plus")
                }
                Button { keep(selectedItems.compactMap(\.asset)) } label: { Image(systemName: "archivebox") }

                Spacer()

                Button(selection.count == items.count ? "None" : "All") {
                    if selection.count == items.count {
                        selection.removeAll()
                    } else {
                        selection = Set(items.map(\.id))
                    }
                }
                .font(.subheadline)

                Text("\(selection.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)

                Menu {
                    let assets = selectedItems.compactMap(\.asset)
                    let keptOnly = selectedItems.filter { $0.asset == nil }.map(\.id)
                    if !assets.isEmpty {
                        Button {
                            library.setFavorite(!assets.allSatisfy(\.isFavorite), for: assets)
                        } label: { Label("Favorite / Unfavorite", systemImage: "heart") }
                    }
                    if albumID != nil {
                        Button { removeFromAlbum(Array(selection)) } label: {
                            Label("Remove from Album", systemImage: "rectangle.stack.badge.minus")
                        }
                    }
                    if !assets.isEmpty {
                        Button(role: .destructive) {
                            library.delete(assets) { ok in
                                if ok { endSelection() }
                            }
                        } label: { Label("Delete from Photos", systemImage: "trash") }
                    }
                    if !keptOnly.isEmpty {
                        Button(role: .destructive) { pendingPermanentDelete = keptOnly } label: {
                            Label("Delete TagLens-Only Items", systemImage: "trash.slash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            .font(.title3)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.bar)
    }

    // MARK: Actions

    private func endSelection() {
        selection.removeAll()
        selecting = false
    }

    private func keep(_ assets: [PHAsset]) {
        guard !assets.isEmpty else { return }
        Task { await kept.keep(assets, manual: true, library: library) }
    }

    private func removeFromAlbum(_ ids: [String]) {
        guard let albumID else { return }
        albums.remove(ids, from: albumID)
        kept.releaseIfUnused(ids, albums: albums, library: library)
        selection.subtract(ids)
    }

    private func deletePermanently(_ ids: [String]) {
        for id in ids {
            kept.removeCopy(id)
            albums.removeEverywhere(id)
            tagStore.clear(id)
        }
        pendingPermanentDelete = []
        endSelection()
    }

    private var summary: String {
        let videos = items.reduce(0) { $0 + ($1.isVideo ? 1 : 0) }
        let photos = items.count - videos
        var parts: [String] = []
        if photos > 0 { parts.append("\(photos.formatted()) Photo\(photos == 1 ? "" : "s")") }
        if videos > 0 { parts.append("\(videos.formatted()) Video\(videos == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }
}

struct ReorderDropDelegate: DropDelegate {
    let targetID: String
    @Binding var dragging: String?
    let onMove: (String, String) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != targetID else { return }
        withAnimation(.easeInOut(duration: 0.2)) { onMove(dragging, targetID) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

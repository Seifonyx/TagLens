import SwiftUI
import Photos
import UniformTypeIdentifiers

struct AlbumTargets: Identifiable {
    let id = UUID()
    let ids: [String]
    /// After adding (and copying), delete the originals from Photos.
    var moveOut = false
}

/// The contact sheet: frames on the black rebate, grease-pencil selection, batch actions,
/// full-screen viewer, and drag-to-reorder (when `onMove` is set).
struct MediaGridView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore

    let items: [MediaItem]
    var emptyTitle = "No photos"
    var emptyMessage = ""
    /// Set when showing a TagLens album, to offer "Remove from Album".
    var albumID: UUID? = nil
    /// Non-nil turns on reorder mode: (dragged id, id it was dropped onto).
    var onMove: ((String, String) -> Void)? = nil
    /// Edge print along the top of the sheet.
    var edgeLeading: String? = nil
    var edgeTrailing: String? = nil
    /// Frame numbers carry the custom order.
    var showFrameNumbers = false
    var emptyAction: (String, () -> Void)? = nil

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
            if let edgeLeading, !items.isEmpty {
                HStack(spacing: 10) {
                    EdgeText(edgeLeading)
                    Sprockets(height: 9)
                    if let edgeTrailing, !edgeTrailing.isEmpty { EdgeText(edgeTrailing) }
                }
                .padding(.horizontal, 10)
                .frame(height: 24)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: columnCount), spacing: 3) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    cell(item, number: index + 1)
                }
            }
            .padding(.horizontal, 3)

            if !items.isEmpty {
                VStack(spacing: 8) {
                    Sprockets(height: 9)
                    EdgeText(summary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 18)
            }
        }
        .background(Color.rebate.ignoresSafeArea(edges: [.bottom, .horizontal]))
        .simultaneousGesture(
            MagnificationGesture().onEnded { scale in
                withAnimation(.spring(response: 0.3)) {
                    if scale > 1.25 { columnCount = max(2, columnCount - 1) }
                    if scale < 0.8 { columnCount = min(7, columnCount + 1) }
                }
            }
        )
        .overlay {
            if items.isEmpty { emptyState }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if reordering {
                HStack(spacing: 8) {
                    Image(systemName: "hand.draw")
                    Text("Hold a frame, then drag it to its new place")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.edge)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.rebate)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.edge.opacity(0.35)).frame(height: 1) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if selecting && !reordering { selectionBar }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if !reordering {
                    if selecting {
                        Button(selection.count == items.count ? "None" : "All") {
                            selection = selection.count == items.count ? [] : Set(items.map(\.id))
                        }
                    }
                    Button(selecting ? "Done" : "Select") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            selecting.toggle()
                            selection.removeAll()
                        }
                    }
                    .fontWeight(selecting ? .semibold : .regular)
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
            AddToAlbumSheet(ids: targets.ids, moveOut: targets.moveOut) { ids in
                if targets.moveOut { moveOut(ids) }
            }
            .withStores(library, tagStore, kept, albums)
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

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 14) {
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { _ in
                    Color(white: 0.085).aspectRatio(1, contentMode: .fit).frame(width: 46)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 6)
            .overlay(alignment: .top) { Sprockets(height: 6).offset(y: -7) }
            .overlay(alignment: .bottom) { Sprockets(height: 6).offset(y: 7) }
            .padding(.bottom, 8)

            Text(emptyTitle)
                .font(.display(.title2))
                .foregroundStyle(.white)
            if !emptyMessage.isEmpty {
                Text(emptyMessage)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .frame(maxWidth: 300)
            }
            if let emptyAction {
                Button(action: emptyAction.1) {
                    Text(emptyAction.0).font(.headline).padding(.horizontal, 10).frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.greaseFill)
                .padding(.top, 6)
            }
        }
        .padding(32)
    }

    // MARK: Cell

    @ViewBuilder
    private func cell(_ item: MediaItem, number: Int) -> some View {
        let id = item.id
        let isSelected = selection.contains(id)
        let base = MediaThumbnail(item: item, pixelSize: columnCount <= 3 ? 420 : 300)
            .overlay(alignment: .bottom) { badges(for: item, number: number) }
            .overlay(alignment: .topTrailing) {
                if tagStore.hasTags(id), !selecting {
                    Image(systemName: "number")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .padding(5)
                        .accessibilityLabel("Tagged")
                }
            }
            .overlay { if selecting && isSelected { Color.black.opacity(0.15) } }
            .overlay { if selecting { SelectionMark(selected: isSelected) } }
            .accessibilityAddTraits(isSelected ? .isSelected : [])

        if let onMove {
            base
                .overlay(alignment: .topLeading) {
                    Text("\(number)")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(Color.edge)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.rebate.opacity(0.85))
                }
                .scaleEffect(dragging == id ? 0.92 : 1)
                .opacity(dragging == id ? 0.4 : 1)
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
                        UISelectionFeedbackGenerator().selectionChanged()
                    } else {
                        viewer = ViewerContext(items: items, startID: id, albumID: albumID)
                    }
                }
                .contextMenu { contextMenu(for: item) }
        }
    }

    private func badges(for item: MediaItem, number: Int) -> some View {
        HStack(spacing: 4) {
            if showFrameNumbers && !reordering {
                Text("\(number)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color.edge)
            }
            if item.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.white) }
            if kept.inProgress.contains(item.id) {
                ProgressView().controlSize(.mini).tint(Color.edge)
            } else if kept.isKept(item.id) {
                Image(systemName: item.asset == nil ? "archivebox.fill" : "archivebox")
                    .foregroundStyle(Color.edge)
                    .accessibilityLabel(item.asset == nil ? "Only in TagLens" : "Kept")
            }
            Spacer(minLength: 0)
            if item.isVideo {
                Text(Format.duration(item.duration))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .opacity(hasBadges(item) ? 1 : 0)
        }
    }

    private func hasBadges(_ item: MediaItem) -> Bool {
        (showFrameNumbers && !reordering) || item.isFavorite || item.isVideo || kept.isKept(item.id) || kept.inProgress.contains(item.id)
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
        if item.asset != nil {
            Divider()
            Button { moveOut([id]) } label: {
                Label("Keep in TagLens, Delete from Photos", systemImage: "archivebox.circle")
            }
            Button { albumTargets = AlbumTargets(ids: [id], moveOut: true) } label: {
                Label("Move to Album, Delete from Photos", systemImage: "rectangle.stack.badge.plus")
            }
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
        let none = selection.isEmpty
        return VStack(spacing: 0) {
            Rectangle().fill(Color.paperRule).frame(height: 1)
            HStack(alignment: .center, spacing: 4) {
                Text(none ? "Select items" : "\(selection.count) selected")
                    .font(.display(.headline))
                    .foregroundStyle(none ? Color.secondary : Color.grease)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)

                BarAction(title: "Tag", systemImage: "number") { tagTargets = TagTargets(ids: Array(selection)) }
                BarAction(title: "Album", systemImage: "rectangle.stack.badge.plus") { albumTargets = AlbumTargets(ids: Array(selection)) }
                BarAction(title: "Keep", systemImage: "archivebox") { keep(selectedItems.compactMap(\.asset)) }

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
                        Button { moveOut(assets.map(\.localIdentifier)) } label: {
                            Label("Keep in TagLens, Delete from Photos", systemImage: "archivebox.circle")
                        }
                        Button { albumTargets = AlbumTargets(ids: assets.map(\.localIdentifier), moveOut: true) } label: {
                            Label("Move to Album, Delete from Photos", systemImage: "rectangle.stack.badge.plus")
                        }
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
                    VStack(spacing: 3) {
                        Image(systemName: "ellipsis").font(.system(size: 19)).frame(height: 22)
                        Text("More").font(.caption2.weight(.medium))
                    }
                    .frame(minWidth: 56, minHeight: 44)
                }
            }
            .disabled(none)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 6)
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

    /// Copies into TagLens, then deletes from Photos. The items stay in this grid as TagLens copies.
    private func moveOut(_ ids: [String]) {
        let assets = ids.compactMap { library.asset(id: $0) }
        guard !assets.isEmpty else { return }
        Task {
            if await kept.moveOutOfPhotos(assets, library: library) { endSelection() }
        }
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
        if photos > 0 { parts.append("\(photos.formatted()) photo\(photos == 1 ? "" : "s")") }
        if videos > 0 { parts.append("\(videos.formatted()) video\(videos == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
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

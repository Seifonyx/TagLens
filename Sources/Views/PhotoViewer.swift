import SwiftUI
import Photos
import AVKit

struct ViewerContext: Identifiable {
    let id = UUID()
    let items: [MediaItem]
    let startID: String
    var albumID: UUID? = nil
}

struct PhotoViewer: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    private let albumID: UUID?
    @State private var items: [MediaItem]
    @State private var currentID: String
    @State private var index: Int
    @State private var showChrome = true
    @State private var showInfo = false
    @State private var tagTargets: TagTargets?
    @State private var albumTargets: AlbumTargets?
    @State private var shareItems: ShareItems?
    @State private var exporting = false
    @State private var message: String?
    @State private var showDeleteOptions = false
    @State private var confirmReleaseCopy = false

    init(context: ViewerContext) {
        albumID = context.albumID
        _items = State(initialValue: context.items)
        _currentID = State(initialValue: context.startID)
        _index = State(initialValue: context.items.firstIndex { $0.id == context.startID } ?? 0)
    }

    /// The freshest version of the item on screen (favorite state, or now TagLens-only).
    private var current: MediaItem? {
        guard items.indices.contains(index) else { return nil }
        let item = items[index]
        return Resolver.item(item.id, library: library, kept: kept) ?? item
    }

    /// Only a small window of pages is handed to the pager, so huge libraries stay fast.
    private var window: [MediaItem] {
        guard !items.isEmpty else { return [] }
        let i = min(max(index, 0), items.count - 1)
        return Array(items[max(0, i - 8)...min(items.count - 1, i + 8)])
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $currentID) {
                ForEach(window) { item in
                    MediaPage(item: item, isCurrent: item.id == currentID) {
                        withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() }
                    }
                    .tag(item.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            if showChrome, let item = current {
                chrome(for: item)
                    .transition(.opacity)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden(!showChrome)
        .onChange(of: currentID) { newID in index = locate(newID) }
        .sheet(isPresented: $showInfo) {
            if let item = current {
                InfoSheet(item: item).withStores(library, tagStore, kept, albums)
            }
        }
        .sheet(item: $tagTargets) { targets in
            TagEditorView(ids: targets.ids).environmentObject(tagStore)
        }
        .sheet(item: $albumTargets) { targets in
            AddToAlbumSheet(ids: targets.ids, moveOut: targets.moveOut) { ids in
                if targets.moveOut, let id = ids.first, let asset = library.asset(id: id) { moveOut(asset) }
            }
            .withStores(library, tagStore, kept, albums)
        }
        .sheet(item: $shareItems) { share in
            ActivityView(items: share.items)
        }
        .confirmationDialog("Delete", isPresented: $showDeleteOptions, titleVisibility: .hidden) {
            deleteOptions
        }
        .confirmationDialog("Remove TagLens copy?", isPresented: $confirmReleaseCopy, titleVisibility: .visible) {
            Button("Remove Copy", role: .destructive) {
                if let id = current?.id { kept.removeCopy(id) }
            }
        } message: {
            Text("The photo stays in your Photos library. Only TagLens’s own copy is deleted.")
        }
        .alert("TagLens", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    // MARK: Chrome

    private func chrome(for item: MediaItem) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                Spacer()
                VStack(spacing: 3) {
                    Text(Format.day(item.creationDate)).font(.subheadline.weight(.semibold))
                    EdgeText("\(Format.time(item.creationDate)) · FR \(index + 1)/\(items.count)")
                }
                Spacer()
                Button { showInfo = true } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .background(Color.rebate.opacity(0.9).ignoresSafeArea(edges: .top))
            .overlay(alignment: .bottom) { Sprockets(height: 8).padding(.horizontal, 8).offset(y: 6) }

            if item.asset == nil {
                Label("Only in TagLens · deleted from Photos", systemImage: "archivebox.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.edge)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.rebate.opacity(0.9)))
                    .overlay(Capsule().strokeBorder(Color.edge.opacity(0.5)))
                    .padding(.top, 16)
            }

            Spacer()

            VStack(spacing: 10) {
                let tags = tagStore.tags(for: item.id)
                if !tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(tags, id: \.self) { tag in
                                Button { tagTargets = TagTargets(ids: [item.id]) } label: { TagChip(tag: tag) }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                HStack {
                    Button { share(item) } label: {
                        if exporting { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                    }
                    .disabled(exporting)
                    Spacer()
                    Button {
                        if let asset = item.asset { library.setFavorite(!asset.isFavorite, for: [asset]) }
                    } label: {
                        Image(systemName: item.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(item.isFavorite ? Color.greaseMark : Color.white)
                    }
                    .disabled(item.asset == nil)
                    Spacer()
                    Button { tagTargets = TagTargets(ids: [item.id]) } label: { Image(systemName: "number") }
                    Spacer()
                    keepButton(for: item)
                    Spacer()
                    Button { showDeleteOptions = true } label: { Image(systemName: "trash") }
                }
                .font(.title3)
                .frame(height: 44)
                .padding(.horizontal, 28)
            }
            .padding(.top, 14)
            .padding(.bottom, 6)
            .background(Color.rebate.opacity(0.9).ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Sprockets(height: 8).padding(.horizontal, 8).offset(y: -4) }
        }
        .foregroundStyle(.white)
    }

    private func keepButton(for item: MediaItem) -> some View {
        let id = item.id
        return Menu {
            Button { albumTargets = AlbumTargets(ids: [id]) } label: {
                Label("Add to Album…", systemImage: "rectangle.stack.badge.plus")
            }
            if let asset = item.asset {
                if !kept.isKept(id) {
                    Button {
                        Task { await kept.keep([asset], manual: true, library: library) }
                    } label: { Label("Keep in TagLens", systemImage: "archivebox") }
                } else if albums.contains(id) {
                    Button {
                        message = "TagLens keeps a copy of everything in your TagLens albums, so this photo is safe even if you delete it from Photos."
                    } label: { Label("Kept (in a TagLens album)", systemImage: "checkmark.circle") }
                } else {
                    Button(role: .destructive) { confirmReleaseCopy = true } label: {
                        Label("Remove TagLens Copy", systemImage: "archivebox")
                    }
                }
            }
        } label: {
            if kept.inProgress.contains(id) {
                ProgressView()
            } else {
                Image(systemName: kept.isKept(id) ? "archivebox.fill" : "rectangle.stack.badge.plus")
            }
        }
    }

    @ViewBuilder
    private var deleteOptions: some View {
        if let item = current {
            if let albumID, let album = albums.album(albumID) {
                Button("Remove from “\(album.name)”") { removeFromAlbum(item.id, albumID: albumID) }
            }
            if let asset = item.asset {
                if !kept.isKept(item.id) {
                    Button("Keep in TagLens, Delete from Photos") { moveOut(asset) }
                }
                Button("Move to Album, Delete from Photos") {
                    albumTargets = AlbumTargets(ids: [item.id], moveOut: true)
                }
                Button(kept.isKept(item.id) ? "Delete from Photos (TagLens keeps a copy)" : "Delete from Photos",
                       role: .destructive) { deleteFromPhotos(asset) }
            } else {
                Button("Delete Permanently", role: .destructive) { deletePermanently(item.id) }
            }
        }
    }

    // MARK: Actions

    private func locate(_ id: String) -> Int {
        let lo = max(0, index - 12)
        let hi = min(items.count, index + 13)
        if lo < hi, let i = items[lo..<hi].firstIndex(where: { $0.id == id }) { return i }
        return items.firstIndex { $0.id == id } ?? 0
    }

    private func share(_ item: MediaItem) {
        switch item {
        case .kept(let copy):
            shareItems = ShareItems(items: [kept.fileURL(for: copy)])
        case .asset(let asset):
            exporting = true
            Task {
                do {
                    let url = try await library.exportFile(for: asset)
                    shareItems = ShareItems(items: [url])
                } catch {
                    message = "Couldn’t share: \(error.localizedDescription)"
                }
                exporting = false
            }
        }
    }

    private func removeCurrent(_ id: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items.remove(at: i)
        if items.isEmpty {
            dismiss()
            return
        }
        let next = min(i, items.count - 1)
        index = next
        currentID = items[next].id
    }

    private func deleteFromPhotos(_ asset: PHAsset) {
        let id = asset.localIdentifier
        library.delete([asset]) { ok in
            guard ok, let i = items.firstIndex(where: { $0.id == id }) else { return }
            if let copy = kept.item(id) {
                items[i] = .kept(copy)          // still viewable from TagLens's copy
            } else {
                removeCurrent(id)
            }
        }
    }

    /// Copy into TagLens first; delete from Photos only once the copy exists. The viewer then shows the copy.
    private func moveOut(_ asset: PHAsset) {
        Task {
            await kept.keep([asset], manual: true, library: library)
            if kept.isKept(asset.localIdentifier) {
                deleteFromPhotos(asset)
            } else {
                message = "TagLens couldn’t copy this item, so it was left in Photos."
            }
        }
    }

    private func deletePermanently(_ id: String) {
        kept.removeCopy(id)
        albums.removeEverywhere(id)
        tagStore.clear(id)
        removeCurrent(id)
    }

    private func removeFromAlbum(_ id: String, albumID: UUID) {
        albums.remove([id], from: albumID)
        kept.releaseIfUnused([id], albums: albums, library: library)
        removeCurrent(id)
    }
}

// MARK: - Single page

struct MediaPage: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var kept: KeptStore
    let item: MediaItem
    let isCurrent: Bool
    let onTap: () -> Void

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        ZStack {
            if item.isVideo, let player {
                VideoPlayer(player: player)
            } else if let image {
                ZoomableImage(image: image, onSingleTap: onTap)
            } else {
                ProgressView().tint(.white)
            }
        }
        .onAppear(perform: load)
        .onDisappear {
            player?.pause()
            if let requestID { library.imageManager.cancelImageRequest(requestID) }
        }
        .onChange(of: isCurrent) { nowCurrent in
            if !nowCurrent { player?.pause() }
        }
    }

    private func load() {
        let screen = UIScreen.main
        let side = max(screen.bounds.width, screen.bounds.height) * screen.scale * 1.5
        switch item {
        case .asset(let asset):
            if image == nil {
                requestID = library.requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                                 contentMode: .aspectFit) { image = $0 }
            }
            if asset.mediaType == .video, player == nil {
                library.requestPlayer(for: asset) { player = $0 }
            }
        case .kept(let copy):
            let url = kept.fileURL(for: copy)
            if copy.isVideo {
                if image == nil { image = kept.thumbnail(for: copy.id) }
                if player == nil { player = AVPlayer(url: url) }
            } else if image == nil {
                image = kept.thumbnail(for: copy.id)
                Task.detached(priority: .userInitiated) {
                    let full = KeptStore.downsample(url, maxPixel: side)
                    await MainActor.run { if let full { image = full } }
                }
            }
        }
    }
}

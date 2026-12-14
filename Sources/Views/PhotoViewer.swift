import SwiftUI
import Photos
import AVKit

struct ViewerContext: Identifiable {
    let id = UUID()
    let assets: [PHAsset]
    let startID: String
}

struct PhotoViewer: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @Environment(\.dismiss) private var dismiss

    @State private var items: [PHAsset]
    @State private var currentID: String
    @State private var index: Int
    @State private var showChrome = true
    @State private var showInfo = false
    @State private var tagTargets: TagTargets?
    @State private var shareItems: ShareItems?
    @State private var exporting = false
    @State private var errorMessage: String?

    init(context: ViewerContext) {
        _items = State(initialValue: context.assets)
        _currentID = State(initialValue: context.startID)
        _index = State(initialValue: context.assets.firstIndex { $0.localIdentifier == context.startID } ?? 0)
    }

    /// The freshest copy of the asset on screen (so favorite state updates live).
    private var current: PHAsset? {
        guard items.indices.contains(index) else { return nil }
        let asset = items[index]
        return library.asset(id: asset.localIdentifier) ?? asset
    }

    /// Only a small window of pages is handed to the pager, so huge libraries stay fast.
    private var window: [PHAsset] {
        guard !items.isEmpty else { return [] }
        let i = min(max(index, 0), items.count - 1)
        return Array(items[max(0, i - 8)...min(items.count - 1, i + 8)])
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $currentID) {
                ForEach(window, id: \.localIdentifier) { asset in
                    AssetPage(asset: asset, isCurrent: asset.localIdentifier == currentID) {
                        withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() }
                    }
                    .tag(asset.localIdentifier)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            if showChrome, let asset = current {
                chrome(for: asset)
                    .transition(.opacity)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden(!showChrome)
        .onChange(of: currentID) { newID in index = locate(newID) }
        .sheet(isPresented: $showInfo) {
            if let asset = current {
                InfoSheet(asset: asset)
                    .environmentObject(library)
                    .environmentObject(tagStore)
            }
        }
        .sheet(item: $tagTargets) { targets in
            TagEditorView(ids: targets.ids)
                .environmentObject(tagStore)
        }
        .sheet(item: $shareItems) { share in
            ActivityView(items: share.items)
        }
        .alert("Couldn’t Share",
               isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Chrome

    private func chrome(for asset: PHAsset) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(Format.day(asset.creationDate)).font(.subheadline.weight(.semibold))
                    Text("\(Format.time(asset.creationDate))  ·  \(index + 1) of \(items.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { showInfo = true } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 8)
            .background(.ultraThinMaterial)

            Spacer()

            VStack(spacing: 10) {
                let tags = tagStore.tags(for: asset.localIdentifier)
                if !tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(tags, id: \.self) { tag in
                                Button { tagTargets = TagTargets(ids: [asset.localIdentifier]) } label: { TagChip(tag: tag) }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                HStack {
                    Button { share(asset) } label: {
                        if exporting { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                    }
                    .disabled(exporting)
                    Spacer()
                    Button { library.setFavorite(!asset.isFavorite, for: [asset]) } label: {
                        Image(systemName: asset.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(asset.isFavorite ? Color.pink : Color.white)
                    }
                    Spacer()
                    Button { tagTargets = TagTargets(ids: [asset.localIdentifier]) } label: {
                        Image(systemName: "number")
                    }
                    Spacer()
                    Button { deleteAsset(asset) } label: { Image(systemName: "trash") }
                }
                .font(.title3)
                .frame(height: 44)
                .padding(.horizontal, 32)
            }
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .foregroundStyle(.white)
    }

    // MARK: Actions

    private func locate(_ id: String) -> Int {
        let lo = max(0, index - 12)
        let hi = min(items.count, index + 13)
        if lo < hi, let i = items[lo..<hi].firstIndex(where: { $0.localIdentifier == id }) { return i }
        return items.firstIndex { $0.localIdentifier == id } ?? 0
    }

    private func share(_ asset: PHAsset) {
        exporting = true
        Task {
            do {
                let url = try await library.exportFile(for: asset)
                shareItems = ShareItems(items: [url])
            } catch {
                errorMessage = error.localizedDescription
            }
            exporting = false
        }
    }

    private func deleteAsset(_ asset: PHAsset) {
        let id = asset.localIdentifier
        library.delete([asset]) { ok in
            guard ok, let i = items.firstIndex(where: { $0.localIdentifier == id }) else { return }
            items.remove(at: i)
            if items.isEmpty {
                dismiss()
                return
            }
            let next = min(i, items.count - 1)
            index = next
            currentID = items[next].localIdentifier
        }
    }
}

// MARK: - Single page

struct AssetPage: View {
    @EnvironmentObject private var library: PhotoLibrary
    let asset: PHAsset
    let isCurrent: Bool
    let onTap: () -> Void

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        ZStack {
            if asset.mediaType == .video, let player {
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
        if image == nil {
            let screen = UIScreen.main
            let side = max(screen.bounds.width, screen.bounds.height) * screen.scale * 1.5
            requestID = library.requestImage(for: asset,
                                             targetSize: CGSize(width: side, height: side),
                                             contentMode: .aspectFit) { image = $0 }
        }
        if asset.mediaType == .video, player == nil {
            library.requestPlayer(for: asset) { player = $0 }
        }
    }
}

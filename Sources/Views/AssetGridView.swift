import SwiftUI
import Photos

/// Reusable photo grid with multi-select, batch tagging, favorites, delete and a full-screen viewer.
struct AssetGridView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore

    let assets: [PHAsset]
    var emptyTitle = "No Photos"
    var emptyMessage = ""

    @AppStorage("gridColumns") private var columnCount = 4
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var viewer: ViewerContext?
    @State private var tagTargets: TagTargets?

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columnCount), spacing: 2) {
                ForEach(assets, id: \.localIdentifier) { asset in
                    cell(asset)
                }
            }
            if !assets.isEmpty {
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
            if assets.isEmpty {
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
        .safeAreaInset(edge: .bottom) {
            if selecting { selectionBar }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(selecting ? "Done" : "Select") {
                    withAnimation {
                        selecting.toggle()
                        selection.removeAll()
                    }
                }
                .disabled(assets.isEmpty && !selecting)
            }
        }
        .fullScreenCover(item: $viewer) { context in
            PhotoViewer(context: context)
                .environmentObject(library)
                .environmentObject(tagStore)
        }
        .sheet(item: $tagTargets) { targets in
            TagEditorView(ids: targets.ids)
                .environmentObject(tagStore)
        }
    }

    // MARK: Cell

    @ViewBuilder
    private func cell(_ asset: PHAsset) -> some View {
        let id = asset.localIdentifier
        let isSelected = selection.contains(id)
        AssetThumbnail(asset: asset, pixelSize: columnCount <= 3 ? 420 : 300)
            .overlay(alignment: .bottom) {
                HStack(spacing: 4) {
                    if asset.isFavorite { Image(systemName: "heart.fill") }
                    Spacer(minLength: 0)
                    if asset.mediaType == .video { Text(Format.duration(asset.duration)) }
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 2)
                .padding(5)
            }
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
            .onTapGesture {
                if selecting {
                    if isSelected { selection.remove(id) } else { selection.insert(id) }
                } else {
                    viewer = ViewerContext(assets: assets, startID: id)
                }
            }
            .contextMenu {
                Button { tagTargets = TagTargets(ids: [id]) } label: { Label("Edit Tags", systemImage: "number") }
                Button {
                    library.setFavorite(!asset.isFavorite, for: [asset])
                } label: {
                    Label(asset.isFavorite ? "Unfavorite" : "Favorite", systemImage: asset.isFavorite ? "heart.slash" : "heart")
                }
                Divider()
                Button(role: .destructive) { library.delete([asset]) } label: { Label("Delete", systemImage: "trash") }
            }
    }

    // MARK: Selection bar

    private var selectedAssets: [PHAsset] {
        assets.filter { selection.contains($0.localIdentifier) }
    }

    private var selectionBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 20) {
                Button {
                    tagTargets = TagTargets(ids: Array(selection))
                } label: {
                    Label("Tag", systemImage: "number").labelStyle(.titleAndIcon)
                }
                .disabled(selection.isEmpty)

                Button {
                    let chosen = selectedAssets
                    library.setFavorite(!chosen.allSatisfy(\.isFavorite), for: chosen)
                } label: {
                    Image(systemName: "heart")
                }
                .disabled(selection.isEmpty)

                Spacer()

                Button(selection.count == assets.count ? "Deselect All" : "Select All") {
                    if selection.count == assets.count {
                        selection.removeAll()
                    } else {
                        selection = Set(assets.map(\.localIdentifier))
                    }
                }
                .font(.subheadline)

                Spacer()

                Text("\(selection.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)

                Button(role: .destructive) {
                    library.delete(selectedAssets) { ok in
                        if ok {
                            selection.removeAll()
                            selecting = false
                        }
                    }
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(selection.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.bar)
    }

    private var summary: String {
        let videos = assets.reduce(0) { $0 + ($1.mediaType == .video ? 1 : 0) }
        let photos = assets.count - videos
        var parts: [String] = []
        if photos > 0 { parts.append("\(photos.formatted()) Photo\(photos == 1 ? "" : "s")") }
        if videos > 0 { parts.append("\(videos.formatted()) Video\(videos == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }
}

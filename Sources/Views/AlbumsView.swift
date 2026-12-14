import SwiftUI
import Photos

struct AlbumsView: View {
    @EnvironmentObject private var library: PhotoLibrary

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                section("My Albums", library.albums.filter { !$0.isSmart })
                section("Media Types", library.albums.filter(\.isSmart))
            }
            .overlay {
                if library.albums.isEmpty {
                    Text("No albums").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Albums")
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ albums: [Album]) -> some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.title2.bold()).padding(.horizontal)
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(albums) { album in
                        NavigationLink {
                            AlbumScreen(album: album)
                        } label: {
                            AlbumCard(album: album)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 8)
        }
    }
}

struct AlbumCard: View {
    let album: Album

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let key = album.keyAsset {
                    AssetThumbnail(asset: key, pixelSize: 420)
                } else {
                    Color(.secondarySystemBackground).aspectRatio(1, contentMode: .fit)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(album.title).font(.subheadline.weight(.medium)).lineLimit(1)
            Text(album.count.formatted()).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct AlbumScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    let album: Album
    @State private var assets: [PHAsset] = []

    var body: some View {
        AssetGridView(assets: assets)
            .navigationTitle(album.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { assets = library.assets(in: album.collection) }
            .onChange(of: library.revision) { _ in assets = library.assets(in: album.collection) }
    }
}

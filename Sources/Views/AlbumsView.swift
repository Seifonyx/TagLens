import SwiftUI
import Photos

struct AlbumsView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var albums: AlbumStore

    @State private var creating = false
    @State private var newName = ""
    @State private var showSettings = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                tagLensSection
                photosSection("My Albums in Photos", library.albums.filter { !$0.isSmart })
                photosSection("Media Types", library.albums.filter(\.isSmart))
            }
            .navigationTitle("Albums")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { startCreate() } label: { Image(systemName: "plus") }
                }
            }
            .alert("New Album", isPresented: $creating) {
                TextField("Album name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { albums.create(name: newName) }
            } message: {
                Text("TagLens keeps its own copy of every photo you add, so they stay here even if you delete them from Photos.")
            }
            .sheet(isPresented: $showSettings) { SettingsView().environmentObject(updater).environmentObject(kept).environmentObject(albums).environmentObject(tagStore) }
        }
    }

    private func startCreate() {
        newName = ""
        creating = true
    }

    private var tagLensSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TagLens Albums").font(.title2.bold())
                Spacer()
                Button { startCreate() } label: { Label("New", systemImage: "plus") }
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal)

            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(albums.albums) { album in
                    NavigationLink {
                        TagLensAlbumScreen(albumID: album.id)
                    } label: {
                        let items = Resolver.items(album.itemIDs, library: library, kept: kept)
                        AlbumCardView(title: album.name, count: items.count, cover: album.sort == .custom ? items.first : items.sortedByDate(newestFirst: album.sort == .newest).first)
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink {
                    KeptScreen()
                } label: {
                    let first = kept.sortedItems.first
                    AlbumCardView(title: "Kept in TagLens", count: kept.items.count,
                                  cover: first.map { Resolver.item($0.id, library: library, kept: kept) ?? .kept($0) },
                                  systemImage: "archivebox.fill")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func photosSection(_ title: String, _ list: [Album]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.title2.bold()).padding(.horizontal)
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(list) { album in
                        NavigationLink {
                            PhotosAlbumScreen(album: album)
                        } label: {
                            AlbumCardView(title: album.title, count: album.count, cover: album.keyAsset.map(MediaItem.asset))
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

struct AlbumCardView: View {
    let title: String
    let count: Int
    let cover: MediaItem?
    var systemImage: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let cover {
                    MediaThumbnail(item: cover, pixelSize: 420)
                } else {
                    Color(.secondarySystemBackground)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            Image(systemName: systemImage ?? "rectangle.stack")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topLeading) {
                if let systemImage, cover != nil {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Circle().fill(Color.brand))
                        .padding(6)
                }
            }
            Text(title).font(.subheadline.weight(.medium)).lineLimit(1)
            Text(count.formatted()).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - A TagLens album

struct TagLensAlbumScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    let albumID: UUID

    @State private var reordering = false
    @State private var picking = false
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false

    var body: some View {
        if let album = albums.album(albumID) {
            let items = ordered(album)
            MediaGridView(items: items,
                          emptyTitle: "Empty Album",
                          emptyMessage: "Tap + to add photos. TagLens keeps its own copy of everything in this album.",
                          albumID: albumID,
                          onMove: moveHandler)
                .navigationTitle(album.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        if reordering {
                            Button("Done") { reordering = false }.bold()
                        } else {
                            menu(album, items: items)
                        }
                    }
                }
                .sheet(isPresented: $picking) {
                    LibraryPickerSheet(title: "Add to \(album.name)", excluded: Set(album.itemIDs)) { ids in
                        add(ids)
                    }
                    .withStores(library, tagStore, kept, albums)
                }
                .alert("Rename Album", isPresented: $renaming) {
                    TextField("Album name", text: $renameText)
                    Button("Cancel", role: .cancel) {}
                    Button("Rename") { albums.rename(albumID, to: renameText) }
                }
                .confirmationDialog("Delete “\(album.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete Album", role: .destructive) {
                        let ids = albums.delete(albumID)
                        kept.releaseIfUnused(ids, albums: albums, library: library)
                        dismiss()
                    }
                } message: {
                    Text("Photos stay in your Photos library. Copies of photos you already deleted from Photos stay under Kept in TagLens.")
                }
        } else {
            Text("This album was deleted.").foregroundStyle(.secondary)
        }
    }

    private var moveHandler: ((String, String) -> Void)? {
        guard reordering else { return nil }
        let store = albums
        let id = albumID
        return { from, to in store.move(from, to: to, inAlbum: id) }
    }

    private func ordered(_ album: TagLensAlbum) -> [MediaItem] {
        let items = Resolver.items(album.itemIDs, library: library, kept: kept)
        switch album.sort {
        case .custom: return items
        case .newest: return items.sortedByDate(newestFirst: true)
        case .oldest: return items.sortedByDate(newestFirst: false)
        }
    }

    private func menu(_ album: TagLensAlbum, items: [MediaItem]) -> some View {
        Menu {
            Button { picking = true } label: { Label("Add Photos…", systemImage: "plus") }
            Picker("Sort", selection: Binding(get: { album.sort }, set: { newSort in
                if newSort == .custom && album.sort != .custom {
                    albums.setOrder(items.map(\.id), for: albumID)   // start from what's on screen
                }
                albums.setSort(newSort, for: albumID)
            })) {
                ForEach(ItemSort.allCases) { sort in
                    Label(sort.title, systemImage: sort.icon).tag(sort)
                }
            }
            Button {
                if album.sort != .custom {
                    albums.setOrder(items.map(\.id), for: albumID)
                    albums.setSort(.custom, for: albumID)
                }
                reordering = true
            } label: { Label("Edit Order", systemImage: "hand.draw") }
            .disabled(items.count < 2)
            Divider()
            Button {
                renameText = album.name
                renaming = true
            } label: { Label("Rename", systemImage: "pencil") }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete Album", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private func add(_ ids: [String]) {
        albums.add(ids, to: albumID)
        let assets = ids.compactMap { library.asset(id: $0) }
        Task { await kept.keep(assets, manual: false, library: library) }
    }
}

// MARK: - Everything TagLens has a copy of

struct KeptScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker

    var body: some View {
        let items = kept.sortedItems.map { Resolver.item($0.id, library: library, kept: kept) ?? .kept($0) }
        MediaGridView(items: items,
                      emptyTitle: "Nothing Kept Yet",
                      emptyMessage: "Photos in TagLens albums, and photos you choose “Keep in TagLens” for, are copied here. They stay even if you delete them from Photos.")
            .navigationTitle("Kept in TagLens")
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - A Photos album

struct PhotosAlbumScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    let album: Album
    @State private var items: [MediaItem] = []

    var body: some View {
        MediaGridView(items: items)
            .navigationTitle(album.title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { reload() }
            .onChange(of: library.revision) { _ in reload() }
    }

    private func reload() {
        items = library.assets(in: album.collection).map(MediaItem.asset)
    }
}

// MARK: - Pick photos from the library

struct LibraryPickerSheet: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @Environment(\.dismiss) private var dismiss

    let title: String
    var excluded: Set<String> = []
    let onAdd: ([String]) -> Void

    @State private var selection: [String] = []
    @State private var query = ""

    private var assets: [PHAsset] {
        let terms = TagStore.parse(query)
        guard !terms.isEmpty else { return library.assets }
        return library.assets.filter { asset in
            let tags = tagStore.tagSet(for: asset.localIdentifier)
            return terms.allSatisfy { term in tags.contains { $0.hasPrefix(term) } }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 4), spacing: 2) {
                    ForEach(assets, id: \.localIdentifier) { asset in
                        let id = asset.localIdentifier
                        let already = excluded.contains(id)
                        let chosen = selection.contains(id)
                        AssetThumbnail(asset: asset)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: already || chosen ? "checkmark.circle.fill" : "circle")
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(Color.white, already ? Color.gray : Color.brand)
                                    .font(.title3)
                                    .shadow(color: .black.opacity(0.4), radius: 2)
                                    .padding(5)
                            }
                            .overlay { if chosen { Color.white.opacity(0.25) } }
                            .opacity(already ? 0.5 : 1)
                            .onTapGesture {
                                guard !already else { return }
                                if let i = selection.firstIndex(of: id) { selection.remove(at: i) } else { selection.append(id) }
                            }
                    }
                }
            }
            .searchable(text: $query, prompt: "Filter by #tags")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selection.isEmpty ? "Add" : "Add \(selection.count)") {
                        onAdd(selection)
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }
}

// MARK: - Add to a TagLens album

struct AddToAlbumSheet: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    let ids: [String]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New album name", text: $newName)
                        Button("Create") {
                            let album = albums.create(name: newName)
                            add(to: album.id)
                        }
                        .buttonStyle(.borderless)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } footer: {
                    Text("TagLens keeps a copy of everything in its albums, even if you later delete it from Photos.")
                }

                if !albums.albums.isEmpty {
                    Section("TagLens Albums") {
                        ForEach(albums.albums) { album in
                            let all = ids.allSatisfy { album.itemIDs.contains($0) }
                            Button { add(to: album.id) } label: {
                                HStack {
                                    Text(album.name).foregroundStyle(.primary)
                                    Spacer()
                                    if all {
                                        Image(systemName: "checkmark").foregroundStyle(Color.brand)
                                    } else {
                                        Text(album.itemIDs.count.formatted()).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(all)
                        }
                    }
                }
            }
            .navigationTitle(ids.count == 1 ? "Add to Album" : "Add \(ids.count) to Album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func add(to albumID: UUID) {
        albums.add(ids, to: albumID)
        let assets = ids.compactMap { library.asset(id: $0) }
        Task { await kept.keep(assets, manual: false, library: library) }
        dismiss()
    }
}

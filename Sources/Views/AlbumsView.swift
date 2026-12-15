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
    @State private var arranging = false
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var deletingID: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 30) {
                    if albums.albums.isEmpty {
                        Button { startCreate() } label: { NewRollRow(prominent: true) }
                            .buttonStyle(.plain)
                    }

                    ForEach(albums.albums) { album in
                        NavigationLink {
                            TagLensAlbumScreen(albumID: album.id)
                        } label: {
                            roll(for: album)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { startRename(album) } label: { Label("Rename", systemImage: "pencil") }
                            Button { arranging = true } label: { Label("Arrange Albums", systemImage: "arrow.up.arrow.down") }
                            Divider()
                            Button(role: .destructive) { deletingID = album.id } label: {
                                Label("Delete Album", systemImage: "trash")
                            }
                        }
                    }

                    if !albums.albums.isEmpty {
                        Button { startCreate() } label: { NewRollRow() }
                            .buttonStyle(.plain)
                    }

                    NavigationLink { KeptScreen() } label: { keptRoll }
                        .buttonStyle(.plain)

                    photosSection("In Photos", library.albums.filter { !$0.isSmart })
                    photosSection("Media Types", library.albums.filter(\.isSmart))
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle("Albums")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if albums.albums.count > 1 {
                        Button("Arrange") { arranging = true }
                    }
                    Button { startCreate() } label: { Image(systemName: "plus") }
                        .accessibilityLabel("New Album")
                }
            }
            .alert("New Album", isPresented: $creating) {
                TextField("Album name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { albums.create(name: newName) }
            } message: {
                Text("TagLens keeps its own copy of every photo you add, so they stay here even if you delete them from Photos.")
            }
            .alert("Rename Album", isPresented: Binding(get: { renamingID != nil }, set: { if !$0 { renamingID = nil } })) {
                TextField("Album name", text: $renameText)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { if let id = renamingID { albums.rename(id, to: renameText) } }
            }
            .confirmationDialog("Delete this album?",
                                isPresented: Binding(get: { deletingID != nil }, set: { if !$0 { deletingID = nil } }),
                                titleVisibility: .visible) {
                Button("Delete Album", role: .destructive) {
                    if let id = deletingID {
                        let ids = albums.delete(id)
                        kept.releaseIfUnused(ids, albums: albums, library: library)
                    }
                }
            } message: {
                Text("Photos stay in your Photos library. Copies of photos you already deleted from Photos stay under Kept in TagLens.")
            }
            .sheet(isPresented: $arranging) { ArrangeAlbumsSheet().environmentObject(albums) }
            .sheet(isPresented: $showSettings) {
                SettingsView().environmentObject(updater).environmentObject(kept).environmentObject(albums).environmentObject(tagStore)
            }
        }
    }

    private func startCreate() {
        newName = ""
        creating = true
    }

    private func startRename(_ album: TagLensAlbum) {
        renameText = album.name
        renamingID = album.id
    }

    private func roll(for album: TagLensAlbum) -> some View {
        let items = Resolver.items(album.itemIDs, library: library, kept: kept)
        let shown: [MediaItem]
        switch album.sort {
        case .custom: shown = items
        case .newest: shown = items.sortedByDate(newestFirst: true)
        case .oldest: shown = items.sortedByDate(newestFirst: false)
        }
        let keptCount = items.reduce(0) { $0 + (kept.isKept($1.id) ? 1 : 0) }
        let keptLabel: String
        if items.isEmpty { keptLabel = "" }
        else if keptCount == items.count { keptLabel = "All kept" }
        else { keptLabel = "Kept \(keptCount)/\(items.count)" }
        return RollRow(title: album.name, items: Array(shown.prefix(4)), total: items.count,
                       edgeLeading: EdgeFormat.frames(items.count), edgeTrailing: keptLabel)
    }

    private var keptRoll: some View {
        let first = kept.sortedItems.prefix(4).map { Resolver.item($0.id, library: library, kept: kept) ?? .kept($0) }
        let onlyHere = kept.items.keys.filter { library.asset(id: $0) == nil }.count
        return RollRow(title: "Kept in TagLens", items: Array(first), total: kept.items.count,
                       edgeLeading: EdgeFormat.frames(kept.items.count),
                       edgeTrailing: onlyHere > 0 ? "\(onlyHere) only here" : "")
    }

    @ViewBuilder
    private func photosSection(_ title: String, _ list: [Album]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .padding(.bottom, 10)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, album in
                        NavigationLink {
                            PhotosAlbumScreen(album: album)
                        } label: {
                            PhotosAlbumRow(album: album)
                        }
                        .buttonStyle(.plain)
                        if index < list.count - 1 {
                            Rectangle().fill(Color.paperRule).frame(height: 1).padding(.leading, 76)
                        }
                    }
                }
                .background(Color.paperRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
}

/// A Photos album: a small contact frame, its name, and its count.
struct PhotosAlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let key = album.keyAsset {
                    MediaThumbnail(item: .asset(key), pixelSize: 160)
                } else {
                    Color.rebate.aspectRatio(1, contentMode: .fit)
                }
            }
            .frame(width: 48, height: 48)
            .padding(3)
            .background(Color.rebate)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))

            Text(album.title)
                .font(.body)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(album.count.formatted())
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

/// Drag albums into the order they appear on the Albums screen.
struct ArrangeAlbumsSheet: View {
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(albums.albums) { album in
                    HStack {
                        Text(album.name).font(.display(.headline))
                        Spacer()
                        Text(EdgeFormat.frames(album.itemIDs.count))
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .onMove { albums.moveAlbums(from: $0, to: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Arrange Albums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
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
            let keptCount = items.reduce(0) { $0 + (kept.isKept($1.id) ? 1 : 0) }
            MediaGridView(items: items,
                          emptyTitle: "Empty roll",
                          emptyMessage: "Add photos and TagLens keeps its own copy of each one, in the order you arrange.",
                          albumID: albumID,
                          onMove: moveHandler,
                          edgeLeading: "\(album.name) · \(EdgeFormat.frames(items.count))",
                          edgeTrailing: items.isEmpty ? "" : (keptCount == items.count ? "All kept" : "Kept \(keptCount)/\(items.count)"),
                          showFrameNumbers: album.sort == .custom,
                          emptyAction: ("Add Photos", { picking = true }))
                .navigationTitle(album.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        if reordering {
                            Button("Done") { reordering = false }.bold()
                        } else {
                            Button { picking = true } label: { Image(systemName: "plus") }
                                .accessibilityLabel("Add Photos")
                            if items.count > 1 {
                                Button("Arrange") { startArranging(album, items: items) }
                            }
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

    private func startArranging(_ album: TagLensAlbum, items: [MediaItem]) {
        if album.sort != .custom {
            albums.setOrder(items.map(\.id), for: albumID)
            albums.setSort(.custom, for: albumID)
        }
        reordering = true
    }

    private func menu(_ album: TagLensAlbum, items: [MediaItem]) -> some View {
        Menu {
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
                      emptyTitle: "Nothing kept yet",
                      emptyMessage: "Photos in TagLens albums, and photos you choose “Keep in TagLens” for, are copied here. They stay even if you delete them from Photos.",
                      edgeLeading: "Kept · " + EdgeFormat.frames(items.count))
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
        MediaGridView(items: items, edgeLeading: "\(album.title) · \(EdgeFormat.frames(items.count))")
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
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 3) {
                    ForEach(assets, id: \.localIdentifier) { asset in
                        let id = asset.localIdentifier
                        let already = excluded.contains(id)
                        let chosen = selection.contains(id)
                        AssetThumbnail(asset: asset)
                            .overlay { if chosen { Color.black.opacity(0.18) } }
                            .overlay { SelectionMark(selected: chosen) }
                            .overlay(alignment: .bottomLeading) {
                                if already {
                                    EdgeText("In album")
                                        .padding(.horizontal, 4).padding(.vertical, 2)
                                        .background(Color.rebate)
                                }
                            }
                            .opacity(already ? 0.45 : 1)
                            .onTapGesture {
                                guard !already else { return }
                                if let i = selection.firstIndex(of: id) { selection.remove(at: i) } else { selection.append(id) }
                            }
                    }
                }
            }
            .background(Color.rebate.ignoresSafeArea(edges: .bottom))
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
    /// Shown as "Move to Album": the caller deletes from Photos once copies exist.
    var moveOut = false
    /// Called with the ids after they're added and copied into TagLens.
    var onKept: ([String]) -> Void = { _ in }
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
                    Text(moveOut
                         ? "TagLens copies these into the album first, then deletes them from Photos. They stay in TagLens."
                         : "TagLens keeps a copy of everything in its albums, even if you later delete it from Photos.")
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
            .navigationTitle(moveOut ? (ids.count == 1 ? "Move to Album" : "Move \(ids.count) to Album")
                                     : (ids.count == 1 ? "Add to Album" : "Add \(ids.count) to Album"))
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
        let picked = ids
        let done = onKept
        Task {
            await kept.keep(assets, manual: false, library: library)
            done(picked)
        }
        dismiss()
    }
}

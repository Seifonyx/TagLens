import SwiftUI
import Photos
import UniformTypeIdentifiers

struct AlbumsView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var albums: AlbumStore

    @State private var creating = false
    @State private var newName = ""
    @State private var showSettings = false
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var deletingID: UUID?
    @State private var draggingAlbum: UUID?
    @State private var demoOpen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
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
                        .opacity(draggingAlbum == album.id ? 0.4 : 1)
                        .onDrag {
                            draggingAlbum = album.id
                            return NSItemProvider(object: album.id.uuidString as NSString)
                        }
                        .onDrop(of: [UTType.text], delegate: AlbumDropDelegate(target: album.id, dragging: $draggingAlbum, albums: albums))
                        .contextMenu {
                            Button { startRename(album) } label: { Label("Rename", systemImage: "pencil") }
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
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .onDrop(of: [UTType.text], isTargeted: nil) { _ in
                draggingAlbum = nil
                return false
            }
            .background(Color.paper.ignoresSafeArea())
            .navigationTitle("Albums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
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
            .sheet(isPresented: $showSettings) {
                SettingsView().environmentObject(updater).environmentObject(kept).environmentObject(albums).environmentObject(tagStore)
            }
            .navigationDestination(isPresented: $demoOpen) {
                if let id = albums.albums.first?.id { TagLensAlbumScreen(albumID: id) }
            }
            .task {
                guard DemoSeed.openAlbum else { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                demoOpen = true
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
        let items = Resolver.items(album.allIDs, library: library, kept: kept)
        let shown: [MediaItem]
        switch album.sort {
        case .custom: shown = items
        case .newest: shown = items.sortedByDate(newestFirst: true)
        case .oldest: shown = items.sortedByDate(newestFirst: false)
        }
        let keptCount = items.reduce(0) { $0 + (kept.isKept($1.id) ? 1 : 0) }
        var parts = [EdgeFormat.frames(items.count)]
        let sectionCount = album.sectionList.count
        if sectionCount > 0 { parts.append("\(sectionCount) section\(sectionCount == 1 ? "" : "s")") }
        if !items.isEmpty { parts.append(keptCount == items.count ? "All kept" : "\(keptCount) kept") }
        return RollRow(title: album.name, subtitle: parts.joined(separator: " · "),
                       items: Array(shown.prefix(4)), total: items.count)
    }

    private var keptRoll: some View {
        let first = kept.sortedItems.prefix(4).map { Resolver.item($0.id, library: library, kept: kept) ?? .kept($0) }
        let onlyHere = kept.items.keys.filter { library.asset(id: $0) == nil }.count
        var subtitle = EdgeFormat.frames(kept.items.count)
        if onlyHere > 0 { subtitle += " · \(onlyHere) only in TagLens" }
        return RollRow(title: "Kept in TagLens", subtitle: subtitle, items: Array(first), total: kept.items.count)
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
                .background(Color.paperRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }
}

/// Drag an album over another to take its place.
struct AlbumDropDelegate: DropDelegate {
    let target: UUID
    @Binding var dragging: UUID?
    let albums: AlbumStore

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        withAnimation(.easeInOut(duration: 0.2)) { albums.moveAlbum(dragging, to: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

/// A Photos album: a small thumbnail, its name, and its count.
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
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text(album.title)
                .font(.body)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(album.count.formatted())
                .font(.subheadline)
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

// MARK: - A TagLens album

struct TagLensAlbumScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.dismiss) private var dismiss

    let albumID: UUID

    private struct PickTarget: Identifiable {
        let id = UUID()
        let section: UUID?
        let title: String
    }

    private enum SectionPrompt: Equatable { case new, rename(UUID) }

    @State private var picking: PickTarget?
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var sectionPrompt: SectionPrompt?
    @State private var sectionText = ""
    @State private var deletingSection: UUID?

    var body: some View {
        if let album = albums.album(albumID) {
            let groups = makeGroups(album)
            let flat = groups.flatMap(\.items)
            MediaGridView(items: flat,
                          sections: album.sectionList.isEmpty ? nil : groups,
                          emptyTitle: "Empty album",
                          albumID: albumID,
                          onMove: moveHandler(visible: flat.map(\.id)),
                          onAdd: { section in
                              let title = album.sectionList.first(where: { $0.id == section })?.title ?? album.name
                              picking = PickTarget(section: section, title: title)
                          },
                          sectionTargets: [SectionTarget(sectionID: nil, title: "No Section")]
                            + album.sectionList.map { SectionTarget(sectionID: $0.id, title: $0.title) },
                          onMoveToSection: { ids, section in
                              withAnimation(.easeInOut(duration: 0.2)) { albums.move(ids, toSection: section, inAlbum: albumID) }
                          },
                          onSectionCommand: { id, command in handle(command, section: id) })
                .navigationTitle(album.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) { menu(album, items: flat) }
                }
                .sheet(item: $picking) { target in
                    LibraryPickerSheet(title: "Add to \(target.title)", excluded: Set(album.allIDs)) { ids in
                        add(ids, section: target.section)
                    }
                    .withStores(library, tagStore, kept, albums)
                }
                .alert("Rename Album", isPresented: $renaming) {
                    TextField("Album name", text: $renameText)
                    Button("Cancel", role: .cancel) {}
                    Button("Rename") { albums.rename(albumID, to: renameText) }
                }
                .alert(sectionPrompt == .new ? "New Section" : "Rename Section",
                       isPresented: Binding(get: { sectionPrompt != nil }, set: { if !$0 { sectionPrompt = nil } })) {
                    TextField("Section name", text: $sectionText)
                    Button("Cancel", role: .cancel) {}
                    Button(sectionPrompt == .new ? "Add" : "Rename") { commitSection() }
                } message: {
                    if sectionPrompt == .new {
                        Text("Sections split an album into parts, like days of a trip. Drag photos between them.")
                    }
                }
                .confirmationDialog("Delete this section?",
                                    isPresented: Binding(get: { deletingSection != nil }, set: { if !$0 { deletingSection = nil } }),
                                    titleVisibility: .visible) {
                    Button("Delete Section", role: .destructive) {
                        if let id = deletingSection { albums.deleteSection(id, in: albumID) }
                    }
                } message: {
                    Text("Only the heading is removed. Its photos stay in the album, in the section above.")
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

    private func makeGroups(_ album: TagLensAlbum) -> [GridSection] {
        func arranged(_ ids: [String]) -> [MediaItem] {
            let items = Resolver.items(ids, library: library, kept: kept)
            switch album.sort {
            case .custom: return items
            case .newest: return items.sortedByDate(newestFirst: true)
            case .oldest: return items.sortedByDate(newestFirst: false)
            }
        }
        var groups: [GridSection] = []
        let top = arranged(album.itemIDs)
        if !top.isEmpty || album.sectionList.isEmpty {
            groups.append(GridSection(id: "top", items: top))
        }
        for section in album.sectionList {
            groups.append(GridSection(id: section.id.uuidString, sectionID: section.id,
                                      title: section.title, items: arranged(section.itemIDs)))
        }
        return groups
    }

    /// Dragging always works. The first drag in a date-sorted album switches it to your own order,
    /// starting from what is on screen.
    private func moveHandler(visible: [String]) -> (String, String) -> Void {
        let store = albums
        let id = albumID
        return { from, to in
            if store.album(id)?.sort != .custom {
                store.setOrder(visible, for: id)
                store.setSort(.custom, for: id)
            }
            store.move(from, to: to, inAlbum: id)
        }
    }

    private func handle(_ command: SectionCommand, section: UUID) {
        switch command {
        case .rename:
            sectionText = albums.album(albumID)?.sectionList.first(where: { $0.id == section })?.title ?? ""
            sectionPrompt = .rename(section)
        case .moveUp:
            withAnimation { albums.moveSection(section, by: -1, in: albumID) }
        case .moveDown:
            withAnimation { albums.moveSection(section, by: 1, in: albumID) }
        case .delete:
            deletingSection = section
        }
    }

    private func commitSection() {
        switch sectionPrompt {
        case .new:
            albums.addSection(sectionText, to: albumID)
        case .rename(let id):
            albums.renameSection(id, to: sectionText, in: albumID)
        case nil:
            break
        }
        sectionPrompt = nil
    }

    private func menu(_ album: TagLensAlbum, items: [MediaItem]) -> some View {
        Menu {
            Button { picking = PickTarget(section: nil, title: album.name) } label: {
                Label("Add Photos", systemImage: "plus")
            }
            Button {
                sectionText = ""
                sectionPrompt = .new
            } label: { Label("New Section", systemImage: "rectangle.split.1x2") }
            Divider()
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
            } label: { Label("Rename Album", systemImage: "pencil") }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete Album", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Album Options")
    }

    private func add(_ ids: [String], section: UUID?) {
        albums.add(ids, to: albumID, section: section)
        let assets = ids.compactMap { library.asset(id: $0) }
        Task { await kept.keep(assets, manual: false, library: library) }
    }
}

// MARK: - Everything TagLens has a copy of

struct KeptScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var kept: KeptStore

    var body: some View {
        let items = kept.sortedItems.map { Resolver.item($0.id, library: library, kept: kept) ?? .kept($0) }
        MediaGridView(items: items,
                      emptyTitle: "Nothing kept yet",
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
                            .overlay { if chosen { Color.black.opacity(0.18) } }
                            .overlay { SelectionMark(selected: chosen) }
                            .overlay(alignment: .bottomLeading) {
                                if already {
                                    Text("In album")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(Color.black.opacity(0.6), in: Capsule())
                                        .padding(5)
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
                            let all = ids.allSatisfy { album.allIDs.contains($0) }
                            Button { add(to: album.id) } label: {
                                HStack {
                                    Text(album.name).foregroundStyle(.primary)
                                    Spacer()
                                    if all {
                                        Image(systemName: "checkmark").foregroundStyle(Color.brand)
                                    } else {
                                        Text(album.count.formatted()).foregroundStyle(.secondary)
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

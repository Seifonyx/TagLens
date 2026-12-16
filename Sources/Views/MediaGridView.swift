import SwiftUI
import Photos
import UniformTypeIdentifiers

struct AlbumTargets: Identifiable {
    let id = UUID()
    let ids: [String]
    /// After adding (and copying), delete the originals from Photos.
    var moveOut = false
}

/// A run of photos under an optional heading (album sections).
struct GridSection: Identifiable {
    let id: String
    var sectionID: UUID? = nil
    var title: String? = nil
    var items: [MediaItem]
}

/// Where "Move to Section" can send photos. `sectionID` nil is the top of the album.
struct SectionTarget: Identifiable {
    let sectionID: UUID?
    let title: String
    var id: String { sectionID?.uuidString ?? "top" }
}

enum SectionCommand { case rename, moveUp, moveDown, delete }

/// The photo grid: tap to open, hold for actions, drag to rearrange (when `onMove` is set),
/// Select for batch actions. Holding a photo and the selection bar offer the same actions.
struct MediaGridView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @Environment(\.setTabBarHidden) private var setTabBarHidden

    /// Every item, in display order (the viewer pages through these).
    let items: [MediaItem]
    /// Headed groups. Nil shows `items` as one group.
    var sections: [GridSection]? = nil
    var emptyTitle = "No photos"
    var emptyMessage = ""
    /// Set when showing a TagLens album, to offer "Remove from Album".
    var albumID: UUID? = nil
    /// Drag-to-rearrange: (dragged id, id it was dragged onto).
    var onMove: ((String, String) -> Void)? = nil
    /// Shows a grey + tile after the last photo of each group.
    var onAdd: ((UUID?) -> Void)? = nil
    var sectionTargets: [SectionTarget] = []
    var onMoveToSection: (([String], UUID?) -> Void)? = nil
    var onSectionCommand: ((UUID, SectionCommand) -> Void)? = nil
    /// The screen's own options, shown in the ⋯ menu under Select.
    var menu: AnyView? = nil

    @AppStorage("gridColumns") private var columnCount = 4
    @State private var selecting = false
    @State private var selection: Set<String> = []
    @State private var viewer: ViewerContext?
    @State private var tagTargets: TagTargets?
    @State private var albumTargets: AlbumTargets?
    @State private var dragging: String?
    @State private var pendingPermanentDelete: [String] = []

    /// One ⋯ menu per screen: Select first, then the screen's own options.
    private var optionsMenu: some View {
        Menu {
            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    selection.removeAll()
                    selecting = true
                }
            } label: {
                Label("Select", systemImage: "checkmark.circle")
            }
            .disabled(items.isEmpty)
            if let menu {
                Divider()
                menu
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Options")
    }

    private var groups: [GridSection] {
        sections ?? [GridSection(id: "all", items: items)]
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columnCount), spacing: 2) {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.items, id: \.id) { item in
                            cell(item)
                        }
                        if let onAdd, !selecting {
                            addTile(section: group.sectionID, action: onAdd)
                        }
                    } header: {
                        if let title = group.title {
                            header(title, group: group)
                        }
                    }
                }
            }

            footer
        }
        .background(Color.rebate.ignoresSafeArea())
        .onDrop(of: [UTType.text], isTargeted: nil) { _ in
            dragging = nil
            return false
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
            if items.isEmpty && onAdd == nil { emptyState }
        }
        .onChange(of: selecting) { setTabBarHidden($0) }
        .onDisappear { if selecting { setTabBarHidden(false) } }
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                if selecting {
                    Button(selection.count == items.count ? "None" : "All") {
                        selection = selection.count == items.count ? [] : Set(items.map(\.id))
                    }
                }
                if selecting {
                    Button("Done") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            selecting = false
                            selection.removeAll()
                        }
                    }
                    .fontWeight(.semibold)
                } else {
                    optionsMenu
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                if selecting { selectionBar }
            }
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

    // MARK: Header, add tile, footer

    private func header(_ title: String, group: GridSection) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
            Text(group.items.count.formatted())
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.5))
            Spacer(minLength: 8)
            if let sectionID = group.sectionID, let onSectionCommand {
                Menu {
                    Button { onSectionCommand(sectionID, .rename) } label: { Label("Rename Section", systemImage: "pencil") }
                    if let onAdd {
                        Button { onAdd(sectionID) } label: { Label("Add Photos", systemImage: "plus") }
                    }
                    Button { onSectionCommand(sectionID, .moveUp) } label: { Label("Move Up", systemImage: "arrow.up") }
                        .disabled(groups.first(where: { $0.sectionID != nil })?.sectionID == sectionID)
                    Button { onSectionCommand(sectionID, .moveDown) } label: { Label("Move Down", systemImage: "arrow.down") }
                        .disabled(groups.last?.sectionID == sectionID)
                    Divider()
                    Button(role: .destructive) { onSectionCommand(sectionID, .delete) } label: {
                        Label("Delete Section", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 44, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(title) options")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .padding(.top, 22)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.rebate)
        .onDrop(of: [UTType.text], delegate: SectionDropDelegate(section: group.sectionID, dragging: $dragging,
                                                                 onDrop: dropHandler))
    }

    private func addTile(section: UUID?, action: @escaping (UUID?) -> Void) -> some View {
        Button { action(section) } label: {
            Color(white: 0.16)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(Color(white: 0.6))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Photos")
        .onDrop(of: [UTType.text], delegate: SectionDropDelegate(section: section, dragging: $dragging,
                                                                 onDrop: dropHandler))
    }

    private var dropHandler: ((String, UUID?) -> Void)? {
        guard let onMoveToSection else { return nil }
        return { id, section in onMoveToSection([id], section) }
    }

    @ViewBuilder
    private var footer: some View {
        if items.isEmpty && onAdd != nil {
            Text("Tap + to add photos. TagLens keeps its own copy of each one.")
                .font(.footnote)
                .foregroundStyle(Color.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
                .padding(.vertical, 20)
        } else if !items.isEmpty {
            Text(summary)
                .font(.footnote)
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text(emptyTitle)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            if !emptyMessage.isEmpty {
                Text(emptyMessage)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white.opacity(0.65))
                    .frame(maxWidth: 300)
            }
        }
        .padding(32)
    }

    // MARK: Cell

    @ViewBuilder
    private func cell(_ item: MediaItem) -> some View {
        let id = item.id
        let isSelected = selection.contains(id)
        let base = MediaThumbnail(item: item, pixelSize: columnCount <= 3 ? 420 : 300)
            .overlay(alignment: .bottom) { badges(for: item) }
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
            .opacity(dragging == id ? 0.35 : 1)
            .contentShape(Rectangle())
            .onTapGesture { tap(id) }
            .accessibilityAddTraits(isSelected ? .isSelected : [])

        if let onMove, !selecting {
            base
                .onDrag {
                    dragging = id
                    return NSItemProvider(object: id as NSString)
                }
                .onDrop(of: [UTType.text], delegate: ReorderDropDelegate(targetID: id, dragging: $dragging, onMove: onMove))
                .contextMenu { actions(for: [id]) }
        } else {
            base
                .contextMenu { actions(for: selecting && isSelected ? Array(selection) : [id]) }
        }
    }

    private func tap(_ id: String) {
        if selecting {
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
            UISelectionFeedbackGenerator().selectionChanged()
        } else {
            viewer = ViewerContext(items: items, startID: id, albumID: albumID)
        }
    }

    private func badges(for item: MediaItem) -> some View {
        HStack(spacing: 4) {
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
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .opacity(hasBadges(item) ? 1 : 0)
        }
    }

    private func hasBadges(_ item: MediaItem) -> Bool {
        item.isFavorite || item.isVideo || kept.isKept(item.id) || kept.inProgress.contains(item.id)
    }

    // MARK: Actions (shared by hold-menu and selection bar)

    @ViewBuilder
    private func actions(for ids: [String]) -> some View {
        let set = Set(ids)
        let chosen = items.filter { set.contains($0.id) }
        let assets = chosen.compactMap(\.asset)
        let keptOnly = chosen.filter { $0.asset == nil }.map(\.id)
        let many = ids.count > 1

        Button { tagTargets = TagTargets(ids: ids) } label: {
            Label(many ? "Tag \(ids.count) Items" : "Edit Tags", systemImage: "number")
        }
        Button { albumTargets = AlbumTargets(ids: ids) } label: {
            Label("Add to Album…", systemImage: "rectangle.stack.badge.plus")
        }
        if let onMoveToSection, sectionTargets.count > 1 {
            Menu {
                ForEach(sectionTargets) { target in
                    Button(target.title) {
                        onMoveToSection(ids, target.sectionID)
                        endSelection()
                    }
                }
            } label: {
                Label("Move to Section", systemImage: "rectangle.split.1x2")
            }
        }
        if assets.contains(where: { !kept.isKept($0.localIdentifier) }) {
            Button { keep(assets) } label: { Label("Keep in TagLens", systemImage: "archivebox") }
        }
        if !assets.isEmpty {
            let allFavorite = assets.allSatisfy(\.isFavorite)
            Button { library.setFavorite(!allFavorite, for: assets) } label: {
                Label(allFavorite ? "Unfavorite" : "Favorite", systemImage: allFavorite ? "heart.slash" : "heart")
            }
        }
        if albumID != nil {
            Button { removeFromAlbum(ids) } label: { Label("Remove from Album", systemImage: "rectangle.stack.badge.minus") }
        }
        if !assets.isEmpty {
            Divider()
            Button { moveOut(assets.map(\.localIdentifier)) } label: {
                Label("Keep in TagLens, Delete from Photos", systemImage: "archivebox.circle")
            }
            Button { albumTargets = AlbumTargets(ids: assets.map(\.localIdentifier), moveOut: true) } label: {
                Label("Move to Album, Delete from Photos", systemImage: "rectangle.stack.badge.plus")
            }
        }
        Divider()
        if !assets.isEmpty {
            let allKept = assets.allSatisfy { kept.isKept($0.localIdentifier) }
            Button(role: .destructive) {
                library.delete(assets) { ok in if ok { endSelection() } }
            } label: {
                Label(allKept ? "Delete from Photos (Keep Copy)" : "Delete from Photos", systemImage: "trash")
            }
        }
        if !keptOnly.isEmpty {
            Button(role: .destructive) { pendingPermanentDelete = keptOnly } label: {
                Label("Delete Permanently", systemImage: "trash.slash")
            }
        }
    }

    @ViewBuilder
    private var selectionBar: some View {
        let none = selection.isEmpty
        Button { tagTargets = TagTargets(ids: Array(selection)) } label: { Image(systemName: "number") }
            .accessibilityLabel("Tag")
            .disabled(none)
        Button { albumTargets = AlbumTargets(ids: Array(selection)) } label: { Image(systemName: "rectangle.stack.badge.plus") }
            .accessibilityLabel("Add to Album")
            .disabled(none)
        Spacer()
        Text(none ? "Select Items" : "\(selection.count) Selected")
            .font(.headline)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
        Spacer()
        Menu { actions(for: Array(selection)) } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("More Actions")
            .disabled(none)
    }

    // MARK: Doing things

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
        if photos > 0 { parts.append("\(photos.formatted()) Photo\(photos == 1 ? "" : "s")") }
        if videos > 0 { parts.append("\(videos.formatted()) Video\(videos == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }
}

/// Live rearranging: as a dragged photo passes over another, it takes that place.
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

/// Dropping on a section heading or its + tile moves the photo to the end of that section.
struct SectionDropDelegate: DropDelegate {
    let section: UUID?
    @Binding var dragging: String?
    let onDrop: ((String, UUID?) -> Void)?

    func validateDrop(info: DropInfo) -> Bool { dragging != nil && onDrop != nil }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        guard let id = dragging, let onDrop else { return false }
        withAnimation(.easeInOut(duration: 0.2)) { onDrop(id, section) }
        dragging = nil
        return true
    }
}

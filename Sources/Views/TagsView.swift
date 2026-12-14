import SwiftUI
import Photos
import UniformTypeIdentifiers

struct TagsView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore

    @AppStorage("tagsSortByName") private var sortByName = false
    @State private var search = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var importing = false
    @State private var message: String?

    struct TagRow: Identifiable {
        let name: String
        let count: Int
        let cover: PHAsset?
        var id: String { name }
    }

    /// Counts only photos that still exist in the visible library.
    private var rows: [TagRow] {
        var counts: [String: Int] = [:]
        var covers: [String: PHAsset] = [:]
        for asset in library.assets {
            for tag in tagStore.tagSet(for: asset.localIdentifier) {
                counts[tag, default: 0] += 1
                if covers[tag] == nil { covers[tag] = asset }
            }
        }
        let needle = TagStore.normalize(search)
        return counts
            .filter { needle == nil || $0.key.contains(needle!) }
            .map { TagRow(name: $0.key, count: $0.value, cover: covers[$0.key]) }
            .sorted { a, b in
                if sortByName || a.count == b.count { return a.name < b.name }
                return a.count > b.count
            }
    }

    private var untaggedCount: Int {
        library.assets.reduce(0) { $0 + (tagStore.hasTags($1.localIdentifier) ? 0 : 1) }
    }

    var body: some View {
        NavigationStack {
            let rows = self.rows
            List {
                if search.isEmpty {
                    Section {
                        NavigationLink {
                            TagGridScreen(tag: nil)
                        } label: {
                            Label {
                                HStack {
                                    Text("Untagged")
                                    Spacer()
                                    Text(untaggedCount.formatted()).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "questionmark.square.dashed")
                            }
                        }
                    } footer: {
                        Text("Work through untagged items to organize your whole library.")
                    }
                }

                if !rows.isEmpty {
                    Section("\(rows.count) Tag\(rows.count == 1 ? "" : "s")") {
                        ForEach(rows) { row in
                            NavigationLink {
                                TagGridScreen(tag: row.name)
                            } label: {
                                rowLabel(row)
                            }
                            .swipeActions {
                                Button(role: .destructive) { tagStore.deleteTag(row.name) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button { startRename(row.name) } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                Button { startRename(row.name) } label: { Label("Rename", systemImage: "pencil") }
                                Button(role: .destructive) { tagStore.deleteTag(row.name) } label: {
                                    Label("Delete Tag", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if rows.isEmpty && search.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "number.square").font(.system(size: 44)).foregroundStyle(.secondary)
                        Text("No Tags Yet").font(.title3.bold())
                        Text("Open a photo and tap # to tag it, or tap Select in the Library to tag many at once.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .padding(32)
                    .padding(.top, 120)
                }
            }
            .searchable(text: $search, prompt: "Find a tag")
            .navigationTitle("Tags")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { menu }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    do {
                        let n = try tagStore.importBackup(from: url)
                        message = "Imported tags for \(n) item\(n == 1 ? "" : "s")."
                    } catch {
                        message = "That file isn’t a TagLens backup. (\(error.localizedDescription))"
                    }
                case .failure(let error):
                    message = error.localizedDescription
                }
            }
            .alert("Rename Tag", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("new name", text: $renameText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    if let old = renaming { tagStore.rename(old, to: renameText) }
                }
            } message: {
                Text("If another tag already has this name, the two are merged.")
            }
            .alert("Tags Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        }
    }

    private var menu: some View {
        Menu {
            Picker("Sort", selection: $sortByName) {
                Label("Most Used", systemImage: "chart.bar").tag(false)
                Label("Name", systemImage: "textformat").tag(true)
            }
            Divider()
            ShareLink(item: tagStore.fileURL) {
                Label("Export Tags Backup", systemImage: "square.and.arrow.up")
            }
            .disabled(tagStore.isEmpty)
            Button { importing = true } label: {
                Label("Import Tags Backup…", systemImage: "square.and.arrow.down")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    private func rowLabel(_ row: TagRow) -> some View {
        HStack(spacing: 12) {
            Group {
                if let cover = row.cover {
                    AssetThumbnail(asset: cover, pixelSize: 160)
                } else {
                    Color(.secondarySystemBackground)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text("#" + row.name).font(.body.weight(.medium))
            Spacer()
            Text(row.count.formatted()).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func startRename(_ tag: String) {
        renameText = tag
        renaming = tag
    }
}

/// Grid of everything carrying one tag (or nothing, when `tag` is nil).
struct TagGridScreen: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    let tag: String?

    var body: some View {
        AssetGridView(assets: library.assets.filter { asset in
            if let tag { return tagStore.tagSet(for: asset.localIdentifier).contains(tag) }
            return !tagStore.hasTags(asset.localIdentifier)
        }, emptyTitle: tag == nil ? "All Tagged" : "No Photos", emptyMessage: tag == nil ? "Every item has at least one tag." : "")
        .navigationTitle(tag.map { "#" + $0 } ?? "Untagged")
        .navigationBarTitleDisplayMode(.inline)
    }
}

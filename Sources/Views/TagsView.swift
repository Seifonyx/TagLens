import SwiftUI
import Photos
import UniformTypeIdentifiers

struct TagsView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore

    @AppStorage("tagsSortByName") private var sortByName = false
    @State private var search = ""
    @State private var renaming: String?
    @State private var renameText = ""
    @State private var importing = false
    @State private var message: String?

    struct TagRow: Identifiable {
        let name: String
        let count: Int
        let covers: [MediaItem]
        var id: String { name }
    }

    /// Counts photos that still exist in Photos or that TagLens kept a copy of; newest five as the strip.
    private var rows: [TagRow] {
        var members: [String: [MediaItem]] = [:]
        for (id, tags) in tagStore.map {
            guard let item = Resolver.item(id, library: library, kept: kept) else { continue }
            for tag in tags { members[tag, default: []].append(item) }
        }
        let needle = TagStore.normalize(search)
        return members
            .filter { needle == nil || $0.key.contains(needle!) }
            .map { TagRow(name: $0.key, count: $0.value.count,
                          covers: Array($0.value.sortedByDate(newestFirst: true).prefix(5))) }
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
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Untagged").font(.headline)
                                    Text("Work through these to organize your whole library.")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(untaggedCount.formatted())
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                        }
                        .listRowBackground(Color.paper)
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
                                Button(role: .destructive) { deleteTag(row.name) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button { startRename(row.name) } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(Color.edge)
                            }
                            .listRowBackground(Color.paper)
                            .contextMenu {
                                Button { startRename(row.name) } label: { Label("Rename", systemImage: "pencil") }
                                Button(role: .destructive) { deleteTag(row.name) } label: {
                                    Label("Delete Tag", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if rows.isEmpty && search.isEmpty {
                    VStack(spacing: 10) {
                        Text("#").font(.display(.largeTitle)).foregroundStyle(Color.grease)
                        Text("No tags yet").font(.display(.title2))
                        Text("Open a photo and tap # to tag it, or tap Select in the Library to tag many at once.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                    .padding(32)
                    .padding(.top, 120)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.paper.ignoresSafeArea())
            .searchable(text: $search, prompt: "Find a tag")
            .navigationTitle("Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { SettingsButton() }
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
                    if let old = renaming { renameTag(old) }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("#" + row.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.grease)
                    .lineLimit(1)
                Spacer()
                Text(row.count.formatted())
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { i in
                    Group {
                        if i < row.covers.count {
                            MediaThumbnail(item: row.covers[i], pixelSize: 140)
                        } else {
                            Color(white: 0.085).aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 5)
            .background(Color.rebate)
            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("#\(row.name), \(row.count) items")
    }
    private func deleteTag(_ tag: String) {
        tagStore.deleteTag(tag)
        albums.forgetTag(tag)
    }

    private func renameTag(_ old: String) {
        guard let new = TagStore.normalize(renameText), new != old else { return }
        tagStore.rename(old, to: new)
        albums.renameTag(old, to: new)
    }

    private func startRename(_ tag: String) {
        renameText = tag
        renaming = tag
    }
}


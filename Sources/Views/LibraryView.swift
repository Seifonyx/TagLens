import SwiftUI
import Photos

struct LibraryView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var albums: AlbumStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var updater: UpdateChecker

    @AppStorage("libraryFilter") private var filterRaw = AssetFilter.all.rawValue
    @AppStorage("newestFirst") private var newestFirst = true
    @AppStorage("gridColumns") private var columnCount = 4
    @State private var query = ""
    @State private var showSettings = false

    private var filter: AssetFilter { AssetFilter(rawValue: filterRaw) ?? .all }

    var body: some View {
        NavigationStack {
            MediaGridView(items: filteredItems,
                          emptyTitle: query.isEmpty ? "Nothing Here" : "No Matches",
                          emptyMessage: query.isEmpty
                            ? "No items match the \(filter.rawValue.lowercased()) filter."
                            : "No photos are tagged with all of: \(TagStore.parse(query).map { "#" + $0 }.joined(separator: " "))")
                .safeAreaInset(edge: .top, spacing: 0) { filterBar }
                .navigationTitle("Library")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search #tags")
                .searchSuggestions {
                    ForEach(suggestions, id: \.self) { tag in
                        Label("#\(tag)", systemImage: "number")
                            .searchCompletion(completing(tag))
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { optionsMenu }
                }
                .sheet(isPresented: $showSettings) { SettingsView().environmentObject(updater).environmentObject(kept).environmentObject(albums).environmentObject(tagStore) }
        }
    }

    /// Filters sit in plain sight, not behind a menu.
    private var filterBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AssetFilter.allCases) { f in
                        let on = f == filter
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) { filterRaw = f.rawValue }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            HStack(spacing: 5) {
                                if f != .all { Image(systemName: f.icon).font(.caption.weight(.semibold)) }
                                Text(f.short).font(.subheadline.weight(on ? .semibold : .regular))
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .background {
                                Capsule().fill(on ? Color.greaseFill : Color.paperRaised)
                                Capsule().strokeBorder(on ? Color.clear : Color.paperRule)
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(f.rawValue)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .onAppear { proxy.scrollTo(filterRaw, anchor: .center) }
        }
        .background(Color.paper)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.paperRule).frame(height: 1) }
    }

    private var optionsMenu: some View {
        Menu {
            Picker("Sort", selection: $newestFirst) {
                Label("Newest First", systemImage: "arrow.down").tag(true)
                Label("Oldest First", systemImage: "arrow.up").tag(false)
            }
            Picker("Grid Size", selection: $columnCount) {
                Text("3 Columns").tag(3)
                Text("4 Columns").tag(4)
                Text("5 Columns").tag(5)
                Text("6 Columns").tag(6)
            }
            Divider()
            Button { showSettings = true } label: { Label("Settings & Updates", systemImage: "gearshape") }
            if library.status == .limited {
                Divider()
                Button {
                    library.presentLimitedPicker()
                } label: {
                    Label("Choose More Photos…", systemImage: "plus.rectangle.on.rectangle")
                }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .accessibilityLabel("View Options")
    }

    // MARK: Filtering

    /// Photos library plus anything only TagLens still has, newest first.
    private var allItems: [MediaItem] {
        let keptOnly = kept.sortedItems.filter { library.asset(id: $0.id) == nil }
        let assets = library.assets
        if keptOnly.isEmpty { return assets.map(MediaItem.asset) }
        var result: [MediaItem] = []
        result.reserveCapacity(assets.count + keptOnly.count)
        var i = 0, j = 0
        while i < assets.count || j < keptOnly.count {
            let takeAsset: Bool
            if i == assets.count { takeAsset = false }
            else if j == keptOnly.count { takeAsset = true }
            else { takeAsset = (assets[i].creationDate ?? .distantPast) >= (keptOnly[j].creationDate ?? .distantPast) }
            if takeAsset { result.append(.asset(assets[i])); i += 1 } else { result.append(.kept(keptOnly[j])); j += 1 }
        }
        return result
    }

    private var filteredItems: [MediaItem] {
        let terms = TagStore.parse(query)
        var result = allItems.filter { matches($0, terms: terms) }
        if !newestFirst { result.reverse() }
        return result
    }

    private func matches(_ item: MediaItem, terms: [String]) -> Bool {
        let id = item.id
        switch filter {
        case .all: break
        case .photos: if item.isVideo { return false }
        case .videos: if !item.isVideo { return false }
        case .favorites: if !item.isFavorite { return false }
        case .screenshots: if !item.isScreenshot { return false }
        case .tagged: if !tagStore.hasTags(id) { return false }
        case .untagged: if tagStore.hasTags(id) { return false }
        case .kept: if !kept.isKept(id) { return false }
        }
        guard !terms.isEmpty else { return true }
        let tags = tagStore.tagSet(for: id)
        if tags.isEmpty { return false }
        // Every search term must match the start of at least one tag (AND search).
        return terms.allSatisfy { term in tags.contains { $0.hasPrefix(term) } }
    }

    // MARK: Search suggestions

    private var partialTerm: String? {
        guard !query.isEmpty, !query.hasSuffix(" ") else { return nil }
        return query.split(separator: " ").last.flatMap { TagStore.normalize(String($0)) }
    }

    private var suggestions: [String] {
        let used = Set(TagStore.parse(query))
        let all = tagStore.allTagNames.filter { !used.contains($0) || $0 == partialTerm }
        guard let partial = partialTerm else { return Array(all.prefix(10)) }
        return Array(all.filter { $0.hasPrefix(partial) && $0 != partial }.prefix(10))
    }

    private func completing(_ tag: String) -> String {
        var parts = query.split(separator: " ").map(String.init)
        if !query.hasSuffix(" "), !parts.isEmpty { parts.removeLast() }
        parts.append("#" + tag)
        return parts.joined(separator: " ") + " "
    }
}

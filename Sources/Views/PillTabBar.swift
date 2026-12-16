import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case library, tags, albums

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .library: return "Library"
        case .tags: return "Tags"
        case .albums: return "Albums"
        }
    }

    var icon: String {
        switch self {
        case .library: return "photo.on.rectangle.angled"
        case .tags: return "number"
        case .albums: return "rectangle.stack"
        }
    }
}

/// The system tab bar. Built with the iOS 26 SDK it is the floating glass bar: drag across it to
/// switch tabs, and it sits over the content instead of cutting it off.
struct MainTabsView: View {
    @SceneStorage("selectedTab") private var tabRaw = AppTab.library.rawValue

    var body: some View {
        TabView(selection: $tabRaw) {
            LibraryView()
                .tabItem { Label(AppTab.library.title, systemImage: AppTab.library.icon) }
                .tag(AppTab.library.rawValue)
            TagsView()
                .tabItem { Label(AppTab.tags.title, systemImage: AppTab.tags.icon) }
                .tag(AppTab.tags.rawValue)
            AlbumsView()
                .tabItem { Label(AppTab.albums.title, systemImage: AppTab.albums.icon) }
                .tag(AppTab.albums.rawValue)
        }
        .onAppear {
            if let tab = DemoSeed.initialTab { tabRaw = tab }
        }
    }
}

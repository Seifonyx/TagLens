import SwiftUI
import Photos

@main
struct TagLensApp: App {
    @StateObject private var library = PhotoLibrary()
    @StateObject private var tagStore = TagStore()
    @StateObject private var kept = KeptStore()
    @StateObject private var albums = AlbumStore()
    @StateObject private var updater = UpdateChecker()

    var body: some Scene {
        WindowGroup {
            RootView()
                .withStores(library, tagStore, kept, albums)
                .environmentObject(updater)
                .tint(Color.brand)
        }
    }
}

extension Color {
    static let brand = Color(red: 0.96, green: 0.42, blue: 0.16)
}

struct RootView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @EnvironmentObject private var updater: UpdateChecker

    var body: some View {
        Group {
            if library.isAuthorized {
                TabView {
                    LibraryView()
                        .tabItem { Label("Library", systemImage: "photo.on.rectangle") }
                    TagsView()
                        .tabItem { Label("Tags", systemImage: "number") }
                    AlbumsView()
                        .tabItem { Label("Albums", systemImage: "rectangle.stack") }
                }
                // Make sure everything in a TagLens album has a kept copy (catches failed or interrupted copies).
                .task(id: library.revision) {
                    let missing = albums.allItemIDs
                        .filter { !kept.isKept($0) }
                        .compactMap { library.asset(id: $0) }
                    if !missing.isEmpty { await kept.keep(missing, manual: false, library: library) }
                }
            } else {
                PermissionView()
            }
        }
        .task { await updater.check(silent: true) }
        .alert("Update Available", isPresented: $updater.promptUpdate) {
            Button("Install") { updater.installUpdate() }
            Button("Skip This Version") { updater.skipThisBuild() }
            Button("Later", role: .cancel) {}
        } message: {
            Text("\(updater.latestName ?? "A new version of TagLens") is ready. LiveContainer will download it and replace the current version.")
        }
        .alert("TagLens", isPresented: Binding(get: { kept.lastError != nil }, set: { if !$0 { kept.lastError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(kept.lastError ?? "")
        }
    }
}

struct PermissionView: View {
    @EnvironmentObject private var library: PhotoLibrary

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "number.square.fill")
                .font(.system(size: 72))
                .foregroundStyle(Color.brand)
            Text("TagLens")
                .font(.largeTitle.bold())
            Text("Organize your photo library with #tags. Tags are saved only on this device and never leave it.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if library.status == .notDetermined {
                Button {
                    Task { await library.requestAccess() }
                } label: {
                    Text("Allow Photo Access").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                Text("Photo access is turned off. Turn it on in Settings to use TagLens.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(32)
        .frame(maxWidth: 420)
    }
}

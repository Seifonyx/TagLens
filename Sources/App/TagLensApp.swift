import SwiftUI
import Photos

@main
struct TagLensApp: App {
    @StateObject private var library = PhotoLibrary()
    @StateObject private var tagStore = TagStore()
    @StateObject private var kept = KeptStore()
    @StateObject private var albums = AlbumStore()
    @StateObject private var updater = UpdateChecker()

    init() { Appearance.apply() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .withStores(library, tagStore, kept, albums)
                .environmentObject(updater)
                .tint(Color.grease)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @EnvironmentObject private var tagStore: TagStore
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @EnvironmentObject private var updater: UpdateChecker

    var body: some View {
        Group {
            if library.isAuthorized {
                MainTabsView()
                // Make sure everything in a TagLens album has a kept copy (catches failed or interrupted copies).
                .task(id: library.revision) {
                    await DemoSeed.seedIfNeeded(library: library, tags: tagStore, albums: albums, kept: kept)
                    let missing = albums.allItemIDs
                        .filter { !kept.isKept($0) }
                        .compactMap { library.asset(id: $0) }
                    if !missing.isEmpty { await kept.keep(missing, manual: false, library: library) }
                }
            } else {
                PermissionView()
            }
        }
        .task { if !DemoSeed.isOn { await updater.check(silent: true) } }
        .alert("Update Available", isPresented: $updater.promptUpdate) {
            Button("Install") { updater.installUpdate() }
            Button("Skip This Version") { updater.skipThisBuild() }
            Button("Later", role: .cancel) {}
        } message: {
            Text("\(updater.latestName ?? "A new version of TagLens") is ready. TagLens will close and hand the update to LiveContainer through Safari. Your tags, albums and kept photos stay.")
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
        ZStack {
            Color.rebate.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Sprockets(height: 14).padding(.horizontal, -24)
                EdgeText("TagLens · Roll 01", large: true).padding(.top, 22)
                Text("Load your library")
                    .font(.marker(40, relativeTo: .largeTitle))
                    .foregroundStyle(.white)
                    .padding(.top, 8)
                Text("Tag photos with #hashtags, sort them into albums in your own order, and keep copies that survive deleting from Photos. Everything stays on this iPhone.")
                    .font(.body)
                    .foregroundStyle(Color.white.opacity(0.72))
                    .padding(.top, 12)

                Group {
                    if library.status == .notDetermined {
                        Button {
                            Task { await library.requestAccess() }
                        } label: {
                            Text("Allow Photo Access").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.greaseFill)
                    } else {
                        Text("Photo access is turned off. Turn it on in Settings to use TagLens.")
                            .font(.footnote)
                            .foregroundStyle(Color.white.opacity(0.72))
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Text("Open Settings").font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.greaseFill)
                        .padding(.top, 12)
                    }
                }
                .padding(.top, 32)
                Sprockets(height: 14).padding(.horizontal, -24).padding(.top, 36)
                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 460)
        }
        .preferredColorScheme(.dark)
    }
}

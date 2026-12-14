import SwiftUI
import Photos

@main
struct TagLensApp: App {
    @StateObject private var library = PhotoLibrary()
    @StateObject private var tagStore = TagStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(tagStore)
                .tint(Color.brand)
        }
    }
}

extension Color {
    static let brand = Color(red: 0.96, green: 0.42, blue: 0.16)
}

struct RootView: View {
    @EnvironmentObject private var library: PhotoLibrary

    var body: some View {
        if library.isAuthorized {
            TabView {
                LibraryView()
                    .tabItem { Label("Library", systemImage: "photo.on.rectangle") }
                TagsView()
                    .tabItem { Label("Tags", systemImage: "number") }
                AlbumsView()
                    .tabItem { Label("Albums", systemImage: "rectangle.stack") }
            }
        } else {
            PermissionView()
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

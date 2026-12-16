import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @EnvironmentObject private var tagStore: TagStore
    @Environment(\.dismiss) private var dismiss

    @State private var keptBytes: Int64?
    @State private var showUpdate = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Installed", "\(updater.currentVersion) (build \(updater.currentBuild))")
                    if updater.checking {
                        HStack { Text("Checking…"); Spacer(); ProgressView() }
                    } else if let name = updater.latestName {
                        if updater.updateAvailable {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(name) is available").font(.headline)
                                if let notes = updater.latestNotes, !notes.isEmpty {
                                    Text(notes).font(.footnote).foregroundStyle(.secondary).lineLimit(6)
                                }
                            }
                            Button {
                                showUpdate = true
                            } label: {
                                Label(updater.install == .ready ? "Restart to Finish Update" : "Update Now",
                                      systemImage: "arrow.down.circle.fill").font(.headline)
                            }
                        } else {
                            Label("TagLens is up to date", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        }
                    }
                    if let error = updater.error {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                    Button("Check for Updates") { Task { await updater.check(silent: false) } }
                        .disabled(updater.checking)
                    Button("Add TagLens Source to LiveContainer") { updater.addSourceToLiveContainer() }
                } header: {
                    Text("Updates")
                } footer: {
                    Text("TagLens checks for new versions when it opens and updates itself: it downloads the new version, swaps it in, and asks you to restart. LiveContainer signs the new version the next time you open TagLens. Your tags, albums and kept photos stay.")
                }

                Section {
                    row("Kept items", kept.items.count.formatted())
                    row("Space used", keptBytes.map(Format.bytes) ?? "…")
                    row("TagLens albums", albums.albums.count.formatted())
                    row("Tagged items", tagStore.map.count.formatted())
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Kept copies live inside LiveContainer’s storage. Removing TagLens from LiveContainer, or deleting LiveContainer itself, deletes them.")
                }

                Section("About") {
                    Link(destination: URL(string: "https://github.com/\(UpdateChecker.owner)/\(UpdateChecker.repo)")!) {
                        Label("TagLens on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
            .sheet(isPresented: $showUpdate) { UpdateSheet().environmentObject(updater) }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task {
                let store = kept
                keptBytes = store.totalBytes()
                if updater.latestName == nil { await updater.check(silent: false) }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}

/// The gear at the top left of every tab. Opens Settings & Updates.
struct SettingsButton: View {
    @EnvironmentObject private var updater: UpdateChecker
    @EnvironmentObject private var kept: KeptStore
    @EnvironmentObject private var albums: AlbumStore
    @EnvironmentObject private var tagStore: TagStore
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: { Image(systemName: "gearshape") }
            .accessibilityLabel("Settings")
            .sheet(isPresented: $showing) {
                SettingsView()
                    .environmentObject(updater)
                    .environmentObject(kept)
                    .environmentObject(albums)
                    .environmentObject(tagStore)
            }
    }
}

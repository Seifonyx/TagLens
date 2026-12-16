import SwiftUI

/// What's new, then Update → progress → Restart. Everything happens inside TagLens.
struct UpdateSheet: View {
    @EnvironmentObject private var updater: UpdateChecker
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 14) {
                            Image(systemName: "arrow.down.app.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(Color.grease)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(updater.latestName ?? "New version")
                                    .font(.title3.weight(.semibold))
                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if let notes = updater.latestNotes {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("What’s New").font(.headline)
                                Text(notes)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }

                footer
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
            }
            .navigationTitle("Update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !updater.busy && updater.install != .ready {
                        Button("Later") { dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(updater.busy)
    }

    private var subtitle: String {
        var parts = ["Installed: \(updater.currentVersion)"]
        if let size = updater.latestSize { parts.append(Format.bytes(Int64(size))) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var footer: some View {
        switch updater.install {
        case .idle:
            VStack(spacing: 10) {
                primary("Update Now") { updater.installUpdate() }
                Button("Skip This Version") {
                    updater.skipThisBuild()
                    dismiss()
                }
                .font(.subheadline)
                if !updater.installsInPlace {
                    Text("TagLens isn’t running inside LiveContainer, so the update opens in Safari.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        case .downloading(let fraction):
            progress(fraction, label: "Downloading… \(Int(fraction * 100))%")
        case .installing:
            progress(nil, label: "Installing…")
        case .ready:
            VStack(spacing: 10) {
                Label("Update installed", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(.green)
                Text("Restart TagLens to finish. Open it again from LiveContainer and the new version starts. Your tags, albums and kept photos stay.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                primary("Restart TagLens") { updater.restart() }
            }
        case .failed(let message):
            VStack(spacing: 10) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                primary("Try Again") { updater.installUpdate() }
                Button("Update Through Safari Instead") { updater.handOffThroughSafari() }
                    .font(.subheadline)
            }
        }
    }

    private func progress(_ fraction: Double?, label: String) -> some View {
        VStack(spacing: 10) {
            if let fraction {
                ProgressView(value: fraction).tint(Color.grease)
            } else {
                ProgressView().tint(Color.grease)
            }
            Text(label)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 88)
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.greaseFill)
    }
}

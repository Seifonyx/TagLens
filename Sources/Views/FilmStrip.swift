import SwiftUI

/// A strip of an album's first frames on black, with "+N" on the last one.
struct FilmStrip: View {
    let items: [MediaItem]
    let total: Int
    var frames = 4

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<frames, id: \.self) { index in
                frame(at: index)
            }
        }
        .padding(3)
        .background(Color.rebate)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func frame(at index: Int) -> some View {
        if index < items.count {
            MediaThumbnail(item: items[index], pixelSize: 300)
                .overlay {
                    if index == frames - 1, total > frames {
                        ZStack {
                            Color.black.opacity(0.55)
                            Text("+\((total - frames + 1).formatted())")
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .frame(maxWidth: .infinity)
        } else {
            Color(white: 0.11)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .frame(maxWidth: .infinity)
        }
    }
}

/// One album on the Albums screen: name and details, then a strip of its photos.
struct RollRow: View {
    let title: String
    var subtitle: String = ""
    let items: [MediaItem]
    let total: Int
    var frames = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            FilmStrip(items: items, total: total, frames: frames)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Dashed outline that starts a new album.
struct NewRollRow: View {
    var prominent = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text("New Album")
                    .font(.headline)
                if prominent {
                    Text("Albums keep their own copies, in the order you arrange.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .foregroundStyle(Color.grease)
        .padding(.horizontal, 16)
        .frame(minHeight: prominent ? 88 : 54)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.grease.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .contentShape(Rectangle())
    }
}

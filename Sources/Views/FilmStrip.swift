import SwiftUI

/// A strip cut from a contact sheet: edge print and sprockets on the rebate, numbered frames between.
struct FilmStrip: View {
    let items: [MediaItem]
    let total: Int
    var frames = 4
    /// Left-hand edge print on the top rebate (count, kept state).
    var edgeLeading: String = ""
    var edgeTrailing: String = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if !edgeLeading.isEmpty { EdgeText(edgeLeading) }
                Sprockets(height: 9)
                if !edgeTrailing.isEmpty { EdgeText(edgeTrailing) }
            }
            .padding(.horizontal, 8)
            .frame(height: 20)

            HStack(spacing: 3) {
                ForEach(0..<frames, id: \.self) { index in
                    frame(at: index)
                }
            }
            .padding(.horizontal, 3)

            HStack(spacing: 3) {
                ForEach(0..<frames, id: \.self) { index in
                    HStack {
                        Text("\(index + 1)")
                        Spacer(minLength: 0)
                        Image(systemName: "arrowtriangle.right.fill").font(.system(size: 5))
                        Text("\(index + 1)A")
                    }
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.edge.opacity(index < items.count ? 0.9 : 0.35))
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 3)
            .frame(height: 16)
            .accessibilityHidden(true)

            Sprockets(height: 9)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }
        .background(Color.rebate)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }

    @ViewBuilder
    private func frame(at index: Int) -> some View {
        if index < items.count {
            MediaThumbnail(item: items[index], pixelSize: 300)
                .overlay {
                    if index == frames - 1, total > frames {
                        ZStack {
                            Color.black.opacity(0.62)
                            Text("+\((total - frames + 1).formatted())")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(Color.edge)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
                .frame(maxWidth: .infinity)
        } else {
            // Unexposed frame.
            Color(white: 0.085)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 1.5))
                .frame(maxWidth: .infinity)
        }
    }
}

/// One album on the Albums screen: marker title on the paper, a strip of its frames under it.
struct RollRow: View {
    let title: String
    let items: [MediaItem]
    let total: Int
    var edgeLeading: String
    var edgeTrailing: String = ""
    var frames = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.marker(25, relativeTo: .title2))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            FilmStrip(items: items, total: total, frames: frames,
                      edgeLeading: edgeLeading, edgeTrailing: edgeTrailing)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(total) items")
        .accessibilityAddTraits(.isButton)
    }
}

/// Dashed, unexposed strip that starts a new album.
struct NewRollRow: View {
    var prominent = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text("New album")
                    .font(prominent ? .marker(24, relativeTo: .title2) : .headline)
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
        .frame(minHeight: prominent ? 96 : 56)
        .background {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.grease.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        }
        .contentShape(Rectangle())
    }
}

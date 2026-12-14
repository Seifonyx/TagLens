import SwiftUI
import Photos
import UIKit

struct TagTargets: Identifiable {
    let id = UUID()
    let ids: [String]
}

struct ShareItems: Identifiable {
    let id = UUID()
    let items: [Any]
}

extension View {
    /// Sheets and full-screen covers get every store explicitly.
    func withStores(_ library: PhotoLibrary, _ tags: TagStore, _ kept: KeptStore, _ albums: AlbumStore) -> some View {
        environmentObject(library)
            .environmentObject(tags)
            .environmentObject(kept)
            .environmentObject(albums)
    }
}

// MARK: - Thumbnails

/// Square thumbnail for a Photos asset or a TagLens-kept copy.
struct MediaThumbnail: View {
    @EnvironmentObject private var kept: KeptStore
    let item: MediaItem
    var pixelSize: CGFloat = 320

    var body: some View {
        switch item {
        case .asset(let asset):
            AssetThumbnail(asset: asset, pixelSize: pixelSize)
        case .kept(let copy):
            Color(.secondarySystemBackground)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image = kept.thumbnail(for: copy.id) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: copy.isVideo ? "video" : "photo").foregroundStyle(.secondary)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
        }
    }
}

struct AssetThumbnail: View {
    @EnvironmentObject private var library: PhotoLibrary
    let asset: PHAsset
    var pixelSize: CGFloat = 320

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID?

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .onAppear(perform: load)
            .onDisappear(perform: cancel)
    }

    private func load() {
        guard image == nil else { return }
        requestID = library.requestImage(for: asset,
                                         targetSize: CGSize(width: pixelSize, height: pixelSize),
                                         contentMode: .aspectFill,
                                         fast: true) { image = $0 }
    }

    private func cancel() {
        if let requestID { library.imageManager.cancelImageRequest(requestID) }
        requestID = nil
    }
}

// MARK: - Tag chip

struct TagChip: View {
    let tag: String
    var systemImage: String?
    var prominent = false

    var body: some View {
        HStack(spacing: 4) {
            Text("#" + tag)
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.bold))
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(prominent ? Color.brand : Color.brand.opacity(0.16)))
        .foregroundStyle(prominent ? Color.white : Color.brand)
    }
}

// MARK: - Flow layout for chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, maxWidth: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(subviews, maxWidth: bounds.width)
        for (subview, point) in zip(subviews, result.points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> (size: CGSize, points: [CGPoint]) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + rowHeight), points)
    }
}

// MARK: - Share sheet

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Zoomable image (pinch + double tap)

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var onSingleTap: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 6
        scrollView.bouncesZoom = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
        ])
        context.coordinator.imageView = imageView

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(singleTap)

        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        if context.coordinator.imageView?.image !== image {
            context.coordinator.imageView?.image = image
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        var onSingleTap: () -> Void = {}

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func handleSingleTap(_ gesture: UITapGestureRecognizer) { onSingleTap() }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scrollView = gesture.view as? UIScrollView else { return }
            if scrollView.zoomScale > 1.01 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scrollView.bounds.width / 3, height: scrollView.bounds.height / 3)
                let rect = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                  width: size.width, height: size.height)
                scrollView.zoom(to: rect, animated: true)
            }
        }
    }
}

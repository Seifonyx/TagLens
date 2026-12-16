import Foundation
import UIKit

/// Screenshot support for CI only: launched with `-TagLensDemo YES`, fills an empty install with
/// synthetic albums, tags and TagLens-only photos (drawn gradients). Never runs otherwise.
@MainActor
enum DemoSeed {
    static var isOn: Bool { PhotoLibrary.demoMode }

    /// `-TagLensTab 0|1|2` picks the first tab for a screenshot.
    static var initialTab: Int? {
        UserDefaults.standard.object(forKey: "TagLensTab") == nil ? nil : UserDefaults.standard.integer(forKey: "TagLensTab")
    }

    /// `-TagLensOpenAlbum YES` opens the first album (screenshots of the album screen).
    static var openAlbum: Bool { isOn && UserDefaults.standard.bool(forKey: "TagLensOpenAlbum") }

    static func seedIfNeeded(library: PhotoLibrary, tags: TagStore, albums: AlbumStore, kept: KeptStore) async {
        guard isOn, albums.albums.isEmpty, kept.items.isEmpty else { return }
        var ids: [String] = []
        let now = Date()
        for i in 0..<30 {
            let id = "demo-\(i)"
            kept.addDemo(id: id, image: image(i), date: now.addingTimeInterval(Double(-i) * 86_000))
            ids.append(id)
        }
        func slice(_ from: Int, _ count: Int) -> [String] { Array(ids.dropFirst(from).prefix(count)) }

        let japan = albums.create(name: "Japan '25")
        albums.add(slice(0, 5), to: japan.id)
        let tokyo = albums.addSection("Tokyo", to: japan.id)
        albums.add(slice(5, 5), to: japan.id, section: tokyo)
        let kyoto = albums.addSection("Kyoto", to: japan.id)
        albums.add(slice(10, 4), to: japan.id, section: kyoto)
        let family = albums.create(name: "Family")
        albums.add(slice(14, 9), to: family.id)
        let receipts = albums.create(name: "Receipts")
        albums.add(slice(23, 3), to: receipts.id)

        tags.add(["travel", "japan"], to: slice(0, 14))
        tags.add(["food"], to: slice(2, 5))
        tags.add(["family"], to: slice(14, 9))
        tags.add(["receipts"], to: slice(23, 3))
        tags.add(["sunset"], to: slice(6, 4))
    }

    private static let palettes: [[UIColor]] = [
        [UIColor(hex: 0xFA9E5C), UIColor(hex: 0xDB4752), UIColor(hex: 0x331F47)],
        [UIColor(hex: 0x8CC7F2), UIColor(hex: 0xD9EBF7), UIColor(hex: 0x4D7A4D)],
        [UIColor(hex: 0x1A2E52), UIColor(hex: 0x386B99), UIColor(hex: 0xD9CCB3)],
        [UIColor(hex: 0xF2E0B3), UIColor(hex: 0xCC8C59), UIColor(hex: 0x66402E)],
        [UIColor(hex: 0x384D33), UIColor(hex: 0x739959), UIColor(hex: 0xD9E6BF)],
        [UIColor(hex: 0xF5CCD6), UIColor(hex: 0xE68C9E), UIColor(hex: 0x59334D)],
        [UIColor(hex: 0x1F1F29), UIColor(hex: 0x4D476B), UIColor(hex: 0xF2BF66)],
        [UIColor(hex: 0xEBEBE6), UIColor(hex: 0xBFBDB3), UIColor(hex: 0x595752)],
    ]

    private static func image(_ i: Int) -> UIImage {
        let size = CGSize(width: 600, height: 750)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let p = palettes[i % palettes.count]
            let cg = ctx.cgContext
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: p.map(\.cgColor) as CFArray, locations: [0, 0.55, 1])!
            let tilt = CGFloat(i % 5) * 30
            cg.drawLinearGradient(gradient, start: CGPoint(x: tilt, y: 0), end: CGPoint(x: size.width - tilt, y: size.height), options: [])
            let horizon = size.height * (0.62 + CGFloat(i % 4) * 0.06)
            p[2].withAlphaComponent(0.85).setFill()
            cg.fill(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon))
            UIColor(white: 1, alpha: 0.75).setFill()
            let r = CGFloat(50 + (i * 37) % 80)
            cg.fillEllipse(in: CGRect(x: CGFloat((i * 173) % 420) + 40, y: CGFloat((i * 97) % 250) + 60, width: r, height: r))
        }
    }
}

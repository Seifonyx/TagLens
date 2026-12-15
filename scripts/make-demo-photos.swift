// Renders synthetic demo photos (soft gradient "landscapes") for CI screenshots.
// Usage: swift scripts/make-demo-photos.swift <output-dir>
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "demo-photos"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

let palettes: [[(CGFloat, CGFloat, CGFloat)]] = [
    [(0.98, 0.62, 0.36), (0.86, 0.28, 0.32), (0.20, 0.12, 0.28)],   // sunset
    [(0.55, 0.78, 0.95), (0.85, 0.92, 0.97), (0.30, 0.48, 0.30)],   // sky over field
    [(0.10, 0.18, 0.32), (0.22, 0.42, 0.60), (0.85, 0.80, 0.70)],   // sea
    [(0.95, 0.88, 0.70), (0.80, 0.55, 0.35), (0.40, 0.25, 0.18)],   // desert
    [(0.22, 0.30, 0.20), (0.45, 0.60, 0.35), (0.85, 0.90, 0.75)],   // forest
    [(0.96, 0.80, 0.84), (0.90, 0.55, 0.62), (0.35, 0.20, 0.30)],   // blossom
    [(0.12, 0.12, 0.16), (0.30, 0.28, 0.42), (0.95, 0.75, 0.40)],   // night city
    [(0.92, 0.92, 0.90), (0.75, 0.74, 0.70), (0.35, 0.34, 0.32)],   // paper / receipt
]

let width = 1200, height = 1500
let space = CGColorSpaceCreateDeviceRGB()

for i in 0..<24 {
    let p = palettes[i % palettes.count]
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
    let colors = p.map { CGColor(red: $0.0, green: $0.1, blue: $0.2, alpha: 1) } as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1])!
    let tilt = CGFloat(i % 5) * 60
    ctx.drawLinearGradient(gradient, start: CGPoint(x: tilt, y: CGFloat(height)), end: CGPoint(x: CGFloat(width) - tilt, y: 0), options: [])
    // A horizon band and a sun/moon disc so frames differ at thumbnail size.
    let horizon = CGFloat(height) * (0.25 + CGFloat(i % 4) * 0.08)
    ctx.setFillColor(CGColor(red: p[2].0 * 0.8, green: p[2].1 * 0.8, blue: p[2].2 * 0.8, alpha: 0.85))
    ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: horizon))
    let r = CGFloat(90 + (i * 37) % 160)
    ctx.setFillColor(CGColor(red: 1, green: 0.95, blue: 0.85, alpha: 0.75))
    ctx.fillEllipse(in: CGRect(x: CGFloat((i * 173) % (width - 300)) + 60, y: horizon + CGFloat((i * 97) % 500) + 80, width: r, height: r))

    guard let image = ctx.makeImage() else { continue }
    let url = URL(fileURLWithPath: out).appendingPathComponent(String(format: "demo-%02d.jpg", i))
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    CGImageDestinationFinalize(dest)
}
print("wrote demo photos to \(out)")

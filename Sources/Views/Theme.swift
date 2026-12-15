import SwiftUI
import UIKit

// MARK: - Contact-sheet palette

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func adaptive(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
}

extension Color {
    /// The film rebate: owns every photo field, in light and dark appearance alike.
    static let rebate = Color(UIColor(hex: 0x0E0E0D))
    /// Slightly lifted rebate for sprocket holes and empty frames.
    static let rebateLift = Color(UIColor(hex: 0x2A2926))
    /// Edge-print amber: frame numbers, counts, kept marks. Only ever on rebate black.
    static let edge = Color(UIColor(hex: 0xC9A227))
    /// Grease pencil: the single tint. Darker on paper so text keeps 4.5:1.
    static let grease = Color(UIColor.adaptive(light: 0xC7361B, dark: 0xF0603F))
    /// Grease pencil drawn over photos (always on black or imagery).
    static let greaseMark = Color(UIColor(hex: 0xF0603F))
    /// Filled controls carrying white text (5.4:1 in both appearances).
    static let greaseFill = Color(UIColor(hex: 0xC7361B))
    /// Chrome ground around the sheets.
    static let paper = Color(UIColor.adaptive(light: 0xF7F6F2, dark: 0x161615))
    /// Raised paper for grouped rows.
    static let paperRaised = Color(UIColor.adaptive(light: 0xFFFFFF, dark: 0x201F1D))
    /// Hairlines on paper.
    static let paperRule = Color(UIColor.adaptive(light: 0xE2DFD6, dark: 0x2E2D2A))

    /// Kept for existing call sites.
    static let brand = grease
}

// MARK: - Type

enum Marker {
    static let fontName = "PermanentMarker-Regular"

    static func uiFont(_ size: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: fontName, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}

extension Font {
    /// Handwritten marker caption: album and roll titles only.
    static func marker(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom(Marker.fontName, size: size, relativeTo: style)
    }

    /// Edge print: frame numbers, counts, sizes. Tabular mono, because it is measurement.
    static let edgePrint = Font.system(.caption2, design: .monospaced).weight(.semibold)
    static let edgePrintLarge = Font.system(.footnote, design: .monospaced).weight(.semibold)
}

/// Amber edge-print text, as printed along the film's rebate.
struct EdgeText: View {
    let text: String
    var large = false

    init(_ text: String, large: Bool = false) {
        self.text = text
        self.large = large
    }

    var body: some View {
        Text(text.uppercased())
            .font(large ? .edgePrintLarge : .edgePrint)
            .monospacedDigit()
            .tracking(0.6)
            .foregroundStyle(Color.edge)
            .lineLimit(1)
    }
}

enum EdgeFormat {
    static func frames(_ n: Int) -> String { "\(n.formatted()) FR" }
}

// MARK: - Navigation bar: marker large titles, paper ground

enum Appearance {
    static func apply() {
        let nav = UINavigationBarAppearance()
        nav.configureWithDefaultBackground()
        nav.largeTitleTextAttributes = [.font: Marker.uiFont(34, relativeTo: .largeTitle)]
        let scroll = UINavigationBarAppearance()
        scroll.configureWithTransparentBackground()
        scroll.backgroundColor = UIColor.adaptive(light: 0xF7F6F2, dark: 0x161615)
        scroll.largeTitleTextAttributes = nav.largeTitleTextAttributes
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = scroll
    }
}

// MARK: - Sprocket strip

/// A row of sprocket holes, as on 35mm film.
struct Sprockets: View {
    var height: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let hole = CGSize(width: height * 0.9, height: height * 0.62)
            let pitch = hole.width * 2.05
            var x: CGFloat = pitch * 0.35
            while x < size.width {
                let rect = CGRect(x: x, y: (size.height - hole.height) / 2, width: hole.width, height: hole.height)
                context.fill(Path(roundedRect: rect, cornerRadius: hole.height * 0.28), with: .color(.rebateLift))
                x += pitch
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Grease-pencil loop (selection)

/// A hand-drawn loop: an ellipse whose radius wobbles and whose ends overshoot, like a grease pencil circle.
struct GreaseLoop: Shape {
    var seed: Int = 0

    func path(in rect: CGRect) -> Path {
        var rng = SeededRandom(seed: UInt64(truncatingIfNeeded: seed &* 2654435761 &+ 1013904223))
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        let start = Double.random(in: 0...(2 * .pi), using: &rng)
        let sweep = 2 * Double.pi * 1.12           // overshoot past the start
        let wobbleA = Double.random(in: 0.025...0.05, using: &rng)
        let wobbleB = Double.random(in: 0.015...0.03, using: &rng)
        let phase = Double.random(in: 0...(2 * .pi), using: &rng)
        var path = Path()
        let steps = 72
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let a = start + sweep * t
            // Spiral slightly inward so the overshoot doesn't trace the same line.
            let drift = 1 - 0.06 * t
            let wobble = 1 + wobbleA * sin(a * 3 + phase) + wobbleB * sin(a * 5 - phase)
            let p = CGPoint(x: center.x + CGFloat(cos(a) * wobble * drift) * rx,
                            y: center.y + CGFloat(sin(a) * wobble * drift) * ry)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Draws itself around the frame when `circled` turns on.
struct GreaseCircle: View {
    let circled: Bool
    var seed: Int
    var lineWidth: CGFloat = 3.2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        GreaseLoop(seed: seed)
            .trim(from: 0, to: progress)
            .stroke(Color.greaseMark, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1)
            .padding(lineWidth + 2)
            .allowsHitTesting(false)
            .onAppear { progress = circled ? 1 : 0 }
            .onChange(of: circled) { on in
                if on {
                    progress = 0
                    if reduceMotion { progress = 1 } else {
                        withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.32)) { progress = 1 }
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.12)) { progress = 0 }
                }
            }
    }
}

// MARK: - Buttons

/// Labeled action used in bars: icon over a short word, 44pt+ target.
struct BarAction: View {
    let title: String
    let systemImage: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage).font(.system(size: 19, weight: .regular))
                Text(title).font(.caption2.weight(.medium))
            }
            .frame(minWidth: 56, minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}

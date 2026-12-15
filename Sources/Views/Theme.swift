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

extension Font {
    /// Display voice for titles: the system face, bold, following Dynamic Type.
    static func display(_ style: Font.TextStyle) -> Font {
        .system(style).weight(.bold)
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
    static func frames(_ n: Int) -> String { "\(n.formatted()) item\(n == 1 ? "" : "s")" }
}

// MARK: - Navigation bar: paper ground

enum Appearance {
    static func apply() {
        let nav = UINavigationBarAppearance()
        nav.configureWithDefaultBackground()
        let scroll = UINavigationBarAppearance()
        scroll.configureWithTransparentBackground()
        scroll.backgroundColor = UIColor.adaptive(light: 0xF7F6F2, dark: 0x161615)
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

// MARK: - Selection

/// Selected: a tint frame inside the photo and a filled check. Selectable: a quiet open ring.
struct SelectionMark: View {
    let selected: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if selected {
                Rectangle()
                    .strokeBorder(Color.greaseMark, lineWidth: 2.5)
            }
            ZStack {
                Circle()
                    .fill(selected ? Color.greaseFill : Color.black.opacity(0.18))
                Circle()
                    .strokeBorder(Color.white, lineWidth: 1.5)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
            .padding(6)
        }
        .animation(.easeOut(duration: 0.15), value: selected)
        .allowsHitTesting(false)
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

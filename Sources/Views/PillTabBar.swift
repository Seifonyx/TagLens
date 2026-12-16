import SwiftUI
import UIKit

enum AppTab: Int, CaseIterable, Identifiable {
    case library, tags, albums

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .library: return "Library"
        case .tags: return "Tags"
        case .albums: return "Albums"
        }
    }

    var icon: String {
        switch self {
        case .library: return "photo.on.rectangle"
        case .tags: return "number"
        case .albums: return "rectangle.stack"
        }
    }

    var selectedIcon: String {
        switch self {
        case .library: return "photo.fill.on.rectangle.fill"
        case .tags: return "number"
        case .albums: return "rectangle.stack.fill"
        }
    }
}

/// Lets a screen hide the tab bar (selection mode shows its own bottom toolbar there).
private struct TabBarHiddenKey: EnvironmentKey {
    static let defaultValue: (Bool) -> Void = { _ in }
}

extension EnvironmentValues {
    var setTabBarHidden: (Bool) -> Void {
        get { self[TabBarHiddenKey.self] }
        set { self[TabBarHiddenKey.self] = newValue }
    }
}

/// Flat, icon-only bar in the screen's own color. The selected tab sits in a soft grey pill with a filled icon.
/// Press and slide across it: the pill grows, a label bubble follows your finger, and tabs switch live.
struct PillTabBar: View {
    @Binding var selection: AppTab

    @State private var pressing = false
    @State private var showLabel = false
    @State private var fingerX: CGFloat = 0
    @State private var pressStart = Date()

    private let pillSize = CGSize(width: 66, height: 43)

    var body: some View {
        GeometryReader { geo in
            let slot = slotWidth(geo.size.width)
            let origin = (geo.size.width - slot * CGFloat(AppTab.allCases.count)) / 2
            ZStack(alignment: .topLeading) {
                // Pill behind the selected tab.
                RoundedRectangle(cornerRadius: 21.5, style: .continuous)
                    .fill(Color.tabPill)
                    .frame(width: pillSize.width * (pressing ? 1.16 : 1),
                           height: pillSize.height * (pressing ? 1.07 : 1))
                    .position(x: origin + slot * (CGFloat(selection.rawValue) + 0.5), y: geo.size.height / 2)

                HStack(spacing: 0) {
                    ForEach(AppTab.allCases) { tab in
                        let selected = tab == selection
                        Image(systemName: selected ? tab.selectedIcon : tab.icon)
                            .font(.system(size: 21, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.primary : Color.tabIdle)
                            .scaleEffect(selected && pressing ? 1.08 : 1)
                            .frame(width: slot, height: geo.size.height)
                            .contentShape(Rectangle())
                            .accessibilityElement()
                            .accessibilityLabel(tab.title)
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { select(tab) }
                    }
                }
                .padding(.leading, origin)

                if showLabel {
                    Text(selection.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(Color(white: 0.92)))
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                        .fixedSize()
                        .position(x: min(max(fingerX, 50), geo.size.width - 50), y: -22)
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        if !pressing {
                            pressStart = Date()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { pressing = true }
                        }
                        fingerX = value.location.x
                        let moved = abs(value.translation.width) > 8
                        if !showLabel && (moved || Date().timeIntervalSince(pressStart) > 0.3) {
                            withAnimation(.easeOut(duration: 0.15)) { showLabel = true }
                        }
                        let index = Int(((value.location.x - origin) / slot).rounded(.down))
                        if let tab = AppTab(rawValue: min(max(index, 0), AppTab.allCases.count - 1)) {
                            select(tab)
                        }
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            pressing = false
                            showLabel = false
                        }
                    }
            )
        }
        .frame(height: 48)
        .padding(.top, 2)
        .background {
            Color.paper
                .ignoresSafeArea(edges: .bottom)
                // Content fades out under the bar, as in Claude, instead of a hard line.
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Color.paper.opacity(0), Color.paper], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                        .offset(y: -18)
                        .allowsHitTesting(false)
                }
        }
    }

    private func slotWidth(_ width: CGFloat) -> CGFloat {
        min(104, (width - 48) / CGFloat(AppTab.allCases.count))
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = tab }
    }
}

extension Color {
    /// The selected-tab pill: a soft step up from the ground.
    static let tabPill = Color(UIColor.adaptive(light: 0xE6E4DE, dark: 0x2B2B29))
    /// Unselected tab icons.
    static let tabIdle = Color(UIColor.adaptive(light: 0x8A8880, dark: 0x9A9A96))
}

/// Keeps every tab alive (scroll position and navigation survive switching) above the bar.
/// The bar takes real space at the bottom, so nothing is hidden behind it.
struct MainTabsView: View {
    @SceneStorage("selectedTab") private var tabRaw = AppTab.library.rawValue
    @State private var barHidden = false

    private var selection: Binding<AppTab> {
        Binding(get: { AppTab(rawValue: tabRaw) ?? .library }, set: { tabRaw = $0.rawValue })
    }

    var body: some View {
        let current = selection.wrappedValue
        ZStack {
            tabContent(LibraryView(), tab: .library, current: current)
            tabContent(TagsView(), tab: .tags, current: current)
            tabContent(AlbumsView(), tab: .albums, current: current)
        }
        .environment(\.setTabBarHidden) { hidden in
            withAnimation(.easeInOut(duration: 0.2)) { barHidden = hidden }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !barHidden {
                PillTabBar(selection: selection)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            if let tab = DemoSeed.initialTab { tabRaw = tab }
        }
    }

    private func tabContent<Content: View>(_ view: Content, tab: AppTab, current: AppTab) -> some View {
        view
            .opacity(tab == current ? 1 : 0)
            .allowsHitTesting(tab == current)
            .accessibilityHidden(tab != current)
    }
}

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
}

/// Icon-only tab bar: thin grey icons, with a soft rounded pill that slides behind the selected tab.
struct PillTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let selected = tab == selection
                Button {
                    guard !selected else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selection = tab }
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 21, weight: .light))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .frame(width: 74, height: 46)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.primary.opacity(0.11))
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .background {
            // Content fades out under the bar instead of a hard edge or divider.
            Color(.systemBackground)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Color(.systemBackground).opacity(0), Color(.systemBackground)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 22)
                        .offset(y: -22)
                        .allowsHitTesting(false)
                }
        }
    }
}

/// Keeps every tab alive (so scroll position and navigation survive switching) under the pill bar.
struct MainTabsView: View {
    @SceneStorage("selectedTab") private var tabRaw = AppTab.library.rawValue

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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PillTabBar(selection: selection)
        }
    }

    private func tabContent<Content: View>(_ view: Content, tab: AppTab, current: AppTab) -> some View {
        view
            .opacity(tab == current ? 1 : 0)
            .allowsHitTesting(tab == current)
            .accessibilityHidden(tab != current)
    }
}

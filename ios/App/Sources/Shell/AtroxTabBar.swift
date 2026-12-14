import DesignSystem
import SwiftUI

/// The app's own bottom bar: icons sitting straight on the background, no glass, stroke or separator.
///
/// Icons only, every tab the same width. The selected one gets a soft-cornered square behind it (sliding from the previous tab)
/// and a small bounce; its name is still its accessibility label. Tapping the selected tab again calls `onReselect`,
/// which pops that tab back to its root like the system bar does.
struct AtroxTabBar: View {
    @Binding var selection: AppTab
    var onReselect: (AppTab) -> Void = { _ in }
    @Namespace private var pill
    /// Counts picks per tab, so only the tab being opened bounces (not the one being left).
    @State private var bounces: [AppTab: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let itemHeight: CGFloat = 52
    static let highlightSize = CGSize(width: 50, height: 40)
    static let highlightRadius: CGFloat = 12

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(.horizontal, Spacing.md)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityIdentifier("tab-bar")
    }

    private var animation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.36, dampingFraction: 0.84)
    }

    private func item(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            if isSelected {
                onReselect(tab)
            } else {
                if !reduceMotion { bounces[tab, default: 0] += 1 }
                withAnimation(animation) { selection = tab }
            }
        } label: {
            Image(systemName: tab.systemImage)
                .font(.system(size: 21, weight: isSelected ? .semibold : .regular))
                .symbolVariant(isSelected ? .fill : .none)
                // A small bounce when a tab is picked; the item itself never changes size.
                .symbolEffect(.bounce.down.byLayer, options: .speed(1.4), value: bounces[tab, default: 0])
                .foregroundStyle(isSelected ? DSColor.textPrimary : DSColor.textSecondary)
                // Just around the icon: a soft-cornered square a little wider than the glyph.
                .frame(width: Self.highlightSize.width, height: Self.highlightSize.height)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Self.highlightRadius, style: .continuous)
                            .fill(DSColor.surfaceRaised.opacity(0.5))
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.itemHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tab-\(tab.rawValue)")
    }
}

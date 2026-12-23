import DesignSystem
import SwiftUI

/// The app's own bottom bar: icons sitting straight on the background, no card, stroke or shadow.
///
/// Icons only, every tab the same width. The selected one gets a soft-cornered square behind it (sliding from the
/// previous tab) and a small bounce; its name is still its accessibility label. Beside the pages on wide windows it is a
/// raised column with names instead. Tapping the selected tab again calls `onReselect`, which pops that tab back to its
/// root like the system bar does.
struct AtroxTabBar: View {
    @Binding var selection: AppTab
    var onReselect: (AppTab) -> Void = { _ in }
    /// Beside the pages on wide windows: icons over their names.
    var isVertical = false
    @Namespace private var pill
    /// Counts picks per tab, so only the tab being opened bounces (not the one being left).
    @State private var bounces: [AppTab: Int] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    static let itemHeight: CGFloat = 52
    private static let highlightSize = CGSize(width: 50, height: 40)
    private static let highlightRadius: CGFloat = 12

    var body: some View {
        Group {
            if isVertical {
                VStack(spacing: Spacing.xs) { items }
                    .padding(Spacing.sm - 2)
                    .dsSurface(RoundedRectangle(cornerRadius: Radius.xl + Spacing.sm, style: .continuous))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.1), radius: colorScheme == .dark ? 16 : 10, y: colorScheme == .dark ? 6 : 3)
            } else {
                HStack(spacing: 0) { items }
                    .padding(.horizontal, Spacing.md)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityIdentifier("tab-bar")
    }

    private var items: some View {
        ForEach(AppTab.allCases, id: \.self) { tab in
            item(tab)
        }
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
                withMotion(animation) { selection = tab }
            }
        } label: {
            if isVertical { sideLabel(tab, isSelected: isSelected) } else { bottomLabel(tab, isSelected: isSelected) }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tab-\(tab.rawValue)")
    }

    private func bottomLabel(_ tab: AppTab, isSelected: Bool) -> some View {
        icon(tab, isSelected: isSelected)
            .font(.system(size: 21, weight: isSelected ? .semibold : .regular))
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

    private func sideLabel(_ tab: AppTab, isSelected: Bool) -> some View {
        VStack(spacing: Spacing.xs) {
            icon(tab, isSelected: isSelected)
                .font(.system(size: 19, weight: .semibold))
            Text(tab.title).font(DSFont.caption.weight(.semibold)).lineLimit(1).fixedSize()
        }
        .foregroundStyle(isSelected ? DSColor.background : DSColor.textSecondary)
        .frame(width: 76, height: 64)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).fill(DSColor.textPrimary)
                    .matchedGeometryEffect(id: "pill", in: pill)
            }
        }
        .contentShape(Rectangle())
    }

    private func icon(_ tab: AppTab, isSelected: Bool) -> some View {
        Image(systemName: tab.systemImage)
            .symbolVariant(isSelected ? .fill : .none)
            // A small bounce when a tab is picked; the item itself never changes size.
            .symbolEffect(.bounce.down.byLayer, options: .speed(1.4), value: bounces[tab, default: 0])
    }
}

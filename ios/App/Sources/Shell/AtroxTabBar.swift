import DesignSystem
import SwiftUI

/// The app's own bottom bar: a floating capsule of icons in which the open tab is a white pill with its name.
///
/// The pill slides to the picked tab and opens there while the others make room. Tapping the selected tab again calls
/// `onReselect`, which pops that tab back to its root like the system bar does.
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

    static let itemHeight: CGFloat = 48

    var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(AppTab.allCases, id: \.self) { tab in
                item(tab)
            }
        }
        .padding(Spacing.sm - 2)
        .dsSurface(RoundedRectangle(cornerRadius: isVertical ? Radius.xl + Spacing.sm : 100, style: .continuous))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.1), radius: colorScheme == .dark ? 16 : 10, y: colorScheme == .dark ? 6 : 3)
        .padding(.horizontal, isVertical ? 0 : Spacing.md)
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
                withMotion(animation) { selection = tab }
            }
        } label: {
            let layout = isVertical ? AnyLayout(VStackLayout(spacing: Spacing.xs)) : AnyLayout(HStackLayout(spacing: Spacing.sm - 2))
            layout {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 19, weight: .semibold))
                    .symbolVariant(isSelected ? .fill : .none)
                    // A small bounce when a tab is picked.
                    .symbolEffect(.bounce.down.byLayer, options: .speed(1.4), value: bounces[tab, default: 0])
                if isSelected || isVertical {
                    Text(tab.title).font(isVertical ? DSFont.caption.weight(.semibold) : DSFont.callout.weight(.bold)).lineLimit(1).fixedSize()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(isSelected ? DSColor.background : DSColor.textSecondary)
            .padding(.horizontal, isSelected && !isVertical ? Spacing.md + 2 : 0)
            .frame(maxWidth: isSelected && !isVertical ? nil : .infinity)
            .frame(width: isVertical ? 76 : nil, height: isVertical ? 64 : Self.itemHeight)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: isVertical ? Radius.xl : 100, style: .continuous).fill(DSColor.textPrimary)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tab-\(tab.rawValue)")
    }
}

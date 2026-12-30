import DesignSystem
import SwiftUI

/// The blocks of the diary, in the order you swipe up through them. Each one has its own colour.
enum DiaryBlock: String, CaseIterable, Identifiable {
    case calories, water, fasting
    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .calories: DSColor.nutritionGreen
        case .water: DSColor.nutritionWater
        case .fasting: DSColor.highlight
        }
    }

    var symbol: String {
        switch self {
        case .calories: "fork.knife"
        case .water: "drop.fill"
        case .fasting: "timer"
        }
    }

    var titleKey: LocalizedStringKey {
        switch self {
        case .calories: "nutrition.block.calories"
        case .water: "nutrition.block.water"
        case .fasting: "nutrition.block.fasting"
        }
    }
}

extension NutritionModel {
    /// Fasting is not offered to someone who is still growing; a fast that is running already can be ended.
    var blocks: [DiaryBlock] { profile?.isMinor == true && activeFast == nil ? [.calories, .water] : DiaryBlock.allCases }
}

private struct DiaryTintKey: EnvironmentKey {
    static let defaultValue: Color = DSColor.accent
}

extension EnvironmentValues {
    /// The colour of the block being drawn; the ring, bars and + buttons pick it up.
    var diaryTint: Color {
        get { self[DiaryTintKey.self] }
        set { self[DiaryTintKey.self] = newValue }
    }
}

/// The centred strip at the bottom of every block: what the next swipe brings, in that block's colour. The diary does not
/// loop, so the last block points back up.
struct DiaryNextStrip: View {
    let next: DiaryBlock
    let goesBack: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Spacing.xxs) {
                Image(systemName: goesBack ? "chevron.compact.up" : "chevron.compact.down")
                    .font(DSFont.icon(.large)).accessibilityHidden(true)
                HStack(spacing: Spacing.xs) {
                    Image(systemName: next.symbol).accessibilityHidden(true)
                    Text(next.titleKey).font(DSFont.headline)
                }
            }
            .foregroundStyle(next.tint)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("nutrition-next-strip")
    }

    static let height: CGFloat = 52
}

/// The main action of a block, filled in the block's colour with ink on it: a light tone in either appearance.
struct DiaryActionButton: View {
    let title: LocalizedStringKey
    let fill: Color
    let action: () -> Void

    init(_ title: LocalizedStringKey, fill: Color, action: @escaping () -> Void) {
        self.title = title
        self.fill = fill
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.onHighlight)
                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                .background(fill, in: DSButtonShape())
        }
        .buttonStyle(.plain)
    }
}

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

    var isLast: Bool { self == Self.allCases.last }

    /// What the strip points at: the next block, or for the last one (the diary does not loop) the block above it.
    var target: DiaryBlock {
        let all = Self.allCases
        let index = all.firstIndex(of: self)!
        return isLast ? all[index - 1] : all[index + 1]
    }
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

/// The centred strip at the bottom of every block: what the next swipe brings, in that block's colour.
struct DiaryNextStrip: View {
    let block: DiaryBlock
    let onTap: () -> Void

    var body: some View {
        let next = block.target
        Button(action: onTap) {
            VStack(spacing: Spacing.xxs) {
                Image(systemName: block.isLast ? "chevron.compact.up" : "chevron.compact.down")
                    .font(.title3.weight(.semibold)).accessibilityHidden(true)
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

/// The main action of a block, filled in the block's colour with ink text so it holds contrast on any hue.
struct DiaryActionButton: View {
    let title: LocalizedStringKey
    let tint: Color
    let action: () -> Void

    init(_ title: LocalizedStringKey, tint: Color, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.onHighlight)
                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                .background(tint, in: DSButtonShape())
        }
        .buttonStyle(.plain)
    }
}

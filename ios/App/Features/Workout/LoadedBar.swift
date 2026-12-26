import DesignSystem
import StrengthKit
import SwiftUI

/// One end of the bar with its plates in the order they go on, the weight of each under it.
struct LoadedBar: View {
    /// Heaviest first, in the display unit.
    let plates: [Double]
    @Environment(\.locale) private var locale
    @State private var isLoaded = false

    var body: some View {
        let heaviest = max(plates.max() ?? 1, 1)
        HStack(alignment: .top, spacing: 0) {
            metal.frame(height: 7).frame(height: Self.height)
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(DSColor.textSecondary).frame(width: 7, height: 28).frame(height: Self.height)
            HStack(alignment: .top, spacing: Self.gap) {
                ForEach(Array(plates.enumerated()), id: \.offset) { index, weight in
                    VStack(spacing: Spacing.xs) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(LinearGradient(colors: [DSColor.accent, DSColor.textSecondary], startPoint: .top, endPoint: .bottom))
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(DSColor.surface.opacity(0.5), lineWidth: 1))
                            .frame(width: Self.plate, height: 38 + 62 * weight / heaviest)
                            .frame(height: Self.height)
                        Text(verbatim: PlateCalculatorView.format(weight, locale: locale)).font(DSFont.numericSmall)
                            .foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.6).frame(width: Self.plate)
                    }
                    // They slide on from the end of the bar, one after the other.
                    .offset(x: isLoaded ? 0 : 80).opacity(isLoaded ? 1 : 0)
                    .dsAnimation(DSMotion.move.delay(0.15 + Double(index) * 0.09), value: isLoaded)
                }
                Color.clear.frame(width: Self.end, height: 1)
            }
            .padding(.leading, Self.gap)
            .frame(minWidth: 3 * (Self.plate + Self.gap) + Self.end, alignment: .leading)
            .background(alignment: .top) {
                metal.frame(height: 13).clipShape(.rect(bottomTrailingRadius: 4, topTrailingRadius: 4)).frame(height: Self.height)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .onAppear { isLoaded = true }
        .accessibilityHidden(true)
    }

    private static let height: CGFloat = 100
    private static let plate: CGFloat = 28
    private static let gap: CGFloat = 3
    private static let end: CGFloat = 20

    private var metal: some View {
        LinearGradient(colors: [DSColor.textSecondary, DSColor.textTertiary], startPoint: .top, endPoint: .bottom)
    }
}

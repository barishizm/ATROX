import DataKit
import DesignSystem
import SwiftUI

/// Seven days, Monday first, in `Calendar` numbers (1 = Sunday … 7 = Saturday).
struct WeekdayPicker: View {
    let selection: [Int]
    let idPrefix: String
    /// The day and whether it is on from now on.
    let onChange: (Int, Bool) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(TrainingWeek.order, id: \.self) { day in
                let isOn = selection.contains(day)
                Button {
                    Haptics.play(.selection)
                    withMotion(DSMotion.state) { onChange(day, !isOn) }
                } label: {
                    VStack(spacing: Spacing.sm) {
                        Text(verbatim: WeekdayNames.short(day, locale: locale))
                            .font(DSFont.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Image(systemName: isOn ? "checkmark" : "circle.fill")
                            .font(isOn ? DSFont.footnote.weight(.bold) : DSFont.icon(.dot))
                            .frame(height: 16)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(isOn ? DSColor.onAccent : DSColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .background(isOn ? DSColor.accentFill : DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(Text(verbatim: WeekdayNames.full(day, locale: locale)))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("\(idPrefix)-\(day)")
            }
        }
        // Seven in a row: beyond this the names would be cut off.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

enum WeekdayNames {
    static func short(_ weekday: Int, locale: Locale) -> String { calendar(locale).shortStandaloneWeekdaySymbols[weekday - 1] }
    static func full(_ weekday: Int, locale: Locale) -> String { calendar(locale).standaloneWeekdaySymbols[weekday - 1] }

    private static func calendar(_ locale: Locale) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }
}

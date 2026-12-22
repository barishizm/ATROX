import DesignSystem
import SwiftUI

/// One month as a grid; days with a workout carry an apricot dot, as in the Workout tab's week strip.
struct MonthCalendarView: View {
    let month: Date
    let trainedDays: Set<Int>
    let calendar: Calendar

    private var days: [Int?] {
        guard let range = calendar.range(of: .day, in: .month, for: month),
              let first = calendar.dateInterval(of: .month, for: month)?.start else { return [] }
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + range.map { Optional($0) }
    }

    /// The day of the month that is today, nil in every other month.
    private var today: Int? {
        let now = Date.now
        return calendar.isDate(now, equalTo: month, toGranularity: .month) ? calendar.component(.day, from: now) : nil
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        return Array(symbols[shift...] + symbols[..<shift])
    }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: Spacing.xs) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(verbatim: symbol).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        VStack(spacing: 2) {
                            Text(verbatim: "\(day)").font(DSFont.callout).monospacedDigit()
                                .foregroundStyle(trainedDays.contains(day) ? DSColor.textPrimary : DSColor.textSecondary)
                            Circle().fill(trainedDays.contains(day) ? DSColor.highlight : .clear).frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if day == today {
                                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).strokeBorder(DSColor.textSecondary, lineWidth: 1.5)
                                    .padding(.horizontal, Spacing.xxs)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(trainedDays.contains(day) ? "history.calendar.trained \(day)" : "\(day)")
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        // Seven columns: beyond this size a two-digit day no longer fits one.
        .lineLimit(1).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("history-calendar")
    }
}

import DataKit
import DesignSystem
import SwiftUI

/// The streak as a calendar: logged days joined into bars, the day each streak broke, and every run so far.
struct NutritionStreakSheet: View {
    let trackedDays: Set<Date>
    let now: Date
    let calendar: Calendar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    private var runs: [StreakRun] { StreakHistory.runs(trackedDays: trackedDays, now: now, calendar: calendar) }
    private var current: Int { runs.last(where: \.isCurrent)?.length ?? 0 }

    /// First of every month from the oldest logged day (at most a year back) to this one, newest first.
    private var months: [Date] {
        let today = calendar.startOfDay(for: now)
        let thisMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let oldest = trackedDays.min().flatMap { calendar.dateInterval(of: .month, for: $0)?.start } ?? thisMonth
        var result: [Date] = []
        var month = thisMonth
        while month >= oldest, result.count < 13 {
            result.append(month)
            guard let previous = calendar.date(byAdding: .month, value: -1, to: month) else { break }
            month = previous
        }
        return result
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    summary
                    legend
                    ForEach(months, id: \.self) { month in
                        StreakMonth(month: month, trackedDays: trackedDays, now: now, calendar: WeekPeriod.mondayCalendar(calendar))
                    }
                    if !runs.isEmpty { runList }
                    Text("nutrition.streak.rule").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.streak.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("nutrition.calendar.done") { dismiss() } }
            .sharedBackgroundVisibility(.hidden) }
        }
        .presentationDetents([.large])
        .screenIdentifier("nutrition-streak-sheet")
    }

    private var summary: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.md) {
            stat(value: current, title: "nutrition.streak.current", symbol: "flame.fill", tint: DSColor.highlight)
            stat(value: StreakHistory.longest(runs), title: "nutrition.streak.longest", symbol: "trophy.fill", tint: DSColor.highlight)
            stat(value: trackedDays.count, title: "nutrition.streak.total", symbol: "checkmark.circle.fill", tint: DSColor.success)
        }
    }

    private func stat(value: Int, title: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(verbatim: "\(value)").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
            Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var legend: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.md) {
            legendItem(color: DSColor.highlight, filled: true, "nutrition.streak.legend.logged")
            legendItem(color: DSColor.error, filled: false, "nutrition.streak.legend.broken")
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }

    private func legendItem(color: Color, filled: Bool, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: Spacing.xs) {
            Circle().fill(filled ? color : .clear).overlay(Circle().stroke(color, lineWidth: 2)).frame(width: 12, height: 12)
            Text(title)
        }
    }

    /// Newest run first: how long it lasted and whether it broke.
    private var runList: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("nutrition.streak.history").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            ForEach(Array(runs.reversed().prefix(12)), id: \.start) { run in
                HStack {
                    Image(systemName: run.isCurrent ? "flame.fill" : "flame").foregroundStyle(run.isCurrent ? DSColor.highlight : DSColor.textTertiary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("nutrition.streak.run.days \(run.length)").font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                        Text(verbatim: range(run)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer()
                    if run.isCurrent {
                        Text("nutrition.streak.run.active").font(DSFont.footnote).foregroundStyle(DSColor.highlight)
                    } else {
                        Text("nutrition.streak.run.broken").font(DSFont.footnote).foregroundStyle(DSColor.error)
                    }
                }
                .padding(Spacing.md)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func range(_ run: StreakRun) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar).day().month(.abbreviated)
        guard run.start != run.end else { return run.start.formatted(style) }
        return "\(run.start.formatted(style)) – \(run.end.formatted(style))"
    }
}

/// One month grid, weeks starting on the locale's first weekday.
private struct StreakMonth: View {
    let month: Date
    let trackedDays: Set<Date>
    let now: Date
    let calendar: Calendar
    @Environment(\.locale) private var locale

    private var cells: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let count = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        let days = (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        return Array(repeating: nil, count: lead) + days
    }

    private var weekdays: [String] {
        // The first weekday stays the one of the phone's region; only the letters follow the app's language.
        var named = calendar
        named.locale = locale
        let symbols = named.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text(month.formatted(Date.FormatStyle(locale: locale, calendar: calendar).month(.wide).year()))
                .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(DSFont.axis).foregroundStyle(DSColor.textTertiary).frame(maxWidth: .infinity)
                }
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        StreakDayCell(date: date, state: StreakHistory.state(of: date, trackedDays: trackedDays, now: now, calendar: calendar),
                                      isToday: calendar.isDate(date, inSameDayAs: now), calendar: calendar)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

private struct StreakDayCell: View {
    let date: Date
    let state: StreakDayState
    let isToday: Bool
    let calendar: Calendar
    @Environment(\.locale) private var locale

    var body: some View {
        ZStack {
            if case let .logged(previous, next) = state {
                // The bar joins neighbouring logged days, so a run reads as one stripe.
                HStack(spacing: 0) {
                    Rectangle().fill(DSColor.highlight.opacity(0.35)).opacity(previous ? 1 : 0)
                    Rectangle().fill(DSColor.highlight.opacity(0.35)).opacity(next ? 1 : 0)
                }
                .frame(height: 30)
                Circle().fill(DSColor.highlight).frame(width: 34, height: 34)
            } else if state == .broken {
                Circle().stroke(DSColor.error, lineWidth: 2).frame(width: 34, height: 34)
            }
            if isToday { Circle().stroke(DSColor.textPrimary, lineWidth: 1.5).frame(width: 38, height: 38) }
            if state == .broken {
                Image(systemName: "xmark").font(DSFont.icon(.small, weight: .bold)).foregroundStyle(DSColor.error)
            } else {
                Text(verbatim: "\(calendar.component(.day, from: date))")
                    .font(DSFont.numericSmall).foregroundStyle(textColor)
            }
        }
        .frame(height: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: Date.FormatStyle(locale: locale, calendar: calendar).day().month(.wide)))
        .accessibilityValue(Text(accessibility))
    }

    private var textColor: Color {
        switch state {
        case .logged: DSColor.onHighlight
        case .future: DSColor.textTertiary.opacity(0.5)
        case .open: DSColor.textPrimary
        default: DSColor.textSecondary
        }
    }

    private var accessibility: LocalizedStringKey {
        switch state {
        case .logged: "nutrition.streak.day.logged"
        case .broken: "nutrition.streak.day.broken"
        default: "nutrition.streak.day.none"
        }
    }
}

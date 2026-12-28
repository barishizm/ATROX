import DataKit
import DesignSystem
import SwiftUI

/// The streak as a calendar: logged and frozen days joined into bars, the day each streak broke, the freezes left, and every run so far.
struct NutritionStreakSheet: View {
    let trackedDays: Set<Date>
    let now: Date
    let calendar: Calendar
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 18
    @Environment(\.locale) private var locale

    private var history: StreakHistory { StreakHistory(trackedDays: trackedDays, now: now, calendar: calendar) }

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
        let history = history
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    summary(history)
                    StreakFreezeCard(left: history.freezesLeft, isFrozen: history.isFrozen)
                    legend
                    ForEach(months, id: \.self) { month in
                        StreakMonth(month: month, history: history, now: now, calendar: WeekPeriod.mondayCalendar(calendar))
                    }
                    if !history.runs.isEmpty { runList(history) }
                    Text("nutrition.streak.rule").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.streak.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { DSToolbarItem(placement: .confirmationAction, role: .primary) { Button("nutrition.calendar.done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .screenIdentifier("nutrition-streak-sheet")
    }

    private func summary(_ history: StreakHistory) -> some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.md) {
            stat(value: history.current, title: "nutrition.streak.current") {
                StreakFlame(size: iconSize, look: .init(streak: history.current, isFrozen: history.isFrozen))
            }
            stat(value: history.longest, title: "nutrition.streak.longest") {
                Image(systemName: "trophy.fill").foregroundStyle(DSColor.highlight)
            }
            stat(value: trackedDays.count, title: "nutrition.streak.total") {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.success)
            }
        }
    }

    private func stat(value: Int, title: LocalizedStringKey, @ViewBuilder icon: () -> some View) -> some View {
        VStack(spacing: Spacing.xs) {
            icon().frame(minHeight: iconSize * 1.3)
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
            legendItem(color: DSColor.flameFill, filled: true, "nutrition.streak.legend.logged")
            legendItem(color: DSColor.iceFill, filled: true, "streak.frozen")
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
    private func runList(_ history: StreakHistory) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("nutrition.streak.history").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            ForEach(Array(history.runs.reversed().prefix(12)), id: \.start) { run in
                let isFrozen = run.isCurrent && history.isFrozen
                HStack {
                    Image(systemName: run.isCurrent ? "flame.fill" : "flame")
                        .foregroundStyle(isFrozen ? DSColor.iceFill : run.isCurrent ? DSColor.flameFill : DSColor.textTertiary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("nutrition.streak.run.days \(run.length)").font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                        Text(verbatim: range(run)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer()
                    if isFrozen {
                        Text("streak.frozen").font(DSFont.footnote).foregroundStyle(DSColor.ice)
                    } else if run.isCurrent {
                        Text("nutrition.streak.run.active").font(DSFont.footnote).foregroundStyle(DSColor.flame)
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
    let history: StreakHistory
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
                        StreakDayCell(date: date, state: history.state(of: date),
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
                link(DSColor.flameFill, previous: previous, next: next)
            } else if case let .frozen(previous, next) = state {
                link(DSColor.iceFill, previous: previous, next: next)
            } else if state == .broken {
                Circle().stroke(DSColor.error, lineWidth: 2).frame(width: 34, height: 34)
            }
            if isToday { Circle().stroke(DSColor.textPrimary, lineWidth: 1.5).frame(width: 38, height: 38) }
            if state == .broken {
                Image(systemName: "xmark").font(DSFont.icon(.small, weight: .bold)).foregroundStyle(DSColor.error)
            } else if case .frozen = state {
                Image(systemName: "snowflake").font(DSFont.icon(.small, weight: .bold)).foregroundStyle(DSColor.onHighlight)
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

    /// The bar joins neighbouring days of a run, so it reads as one stripe.
    @ViewBuilder private func link(_ color: Color, previous: Bool, next: Bool) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(color.opacity(0.35)).opacity(previous ? 1 : 0)
            Rectangle().fill(color.opacity(0.35)).opacity(next ? 1 : 0)
        }
        .frame(height: 30)
        Circle().fill(color).frame(width: 34, height: 34)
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
        case .frozen: "streak.frozen"
        case .broken: "nutrition.streak.day.broken"
        default: "nutrition.streak.day.none"
        }
    }
}

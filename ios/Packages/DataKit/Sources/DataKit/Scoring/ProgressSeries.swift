import Foundation
import StrengthKit

// Pure series preparation behind the progress charts of the Analysis tab (P068): time ranges, thinning for long
// histories, record markers, plateau zones, weekly volume buckets, the training calendar and relative strength.
// No storage, no UI.

// MARK: - Time range

/// The range selector of the progress charts, laid out like Apple Health: a week and a month of days, three and six
/// months of weeks, a year of months.
public enum ChartRange: String, Sendable, CaseIterable, Identifiable {
    case week, month, quarter, halfYear, year

    public var id: String { rawValue }

    /// Days the range reaches back from today (today is the last of them).
    public var days: Int? {
        switch self {
        case .week: 6
        case .month: 29
        case .quarter: 90
        case .halfYear: 181
        case .year: 364
        }
    }

    /// First day number inside the range (nil = unbounded).
    public func startDay(today: Int) -> Int? { days.map { today - $0 } }

    public func contains(day: Int, today: Int) -> Bool {
        guard let start = startDay(today: today) else { return day <= today }
        return day >= start && day <= today
    }

    /// What one chart point stands for: a day over a week or a month, a week over three and six months, a month over
    /// a year.
    public var bucket: ChartBucket {
        switch self {
        case .week, .month: .day
        case .quarter, .halfYear: .week
        case .year: .month
        }
    }

    /// The span the chart shows, in whole buckets ending with the one holding `now`: the last 7 or 30 days, the last
    /// 13 or 26 weeks, the last 12 months.
    public func window(endingAt now: Date, calendar: Calendar = .current) -> DateInterval {
        let calendar = WeekPeriod.mondayCalendar(calendar)
        let (count, component): (Int, Calendar.Component) = switch self {
        case .week: (7, .day)
        case .month: (30, .day)
        case .quarter: (13, .weekOfYear)
        case .halfYear: (26, .weekOfYear)
        case .year: (12, .month)
        }
        let current = calendar.dateInterval(of: bucket.component, for: now) ?? DateInterval(start: now, duration: 86_400)
        let start = calendar.date(byAdding: component, value: -(count - 1), to: current.start) ?? current.start
        return DateInterval(start: start, end: current.end)
    }

    /// Where the vertical grid lines and their labels go: every day over a week, every week start over a month,
    /// every month start over three months and longer.
    public func ticks(in window: DateInterval, calendar: Calendar = .current) -> [Date] {
        let calendar = WeekPeriod.mondayCalendar(calendar)
        let component: Calendar.Component = switch self {
        case .week: .day
        case .month: .weekOfYear
        case .quarter, .halfYear, .year: .month
        }
        var ticks: [Date] = []
        var cursor = calendar.dateInterval(of: component, for: window.start)?.start ?? window.start
        while cursor < window.end {
            if cursor >= window.start { ticks.append(cursor) }
            guard let next = calendar.date(byAdding: component, value: 1, to: cursor), next > cursor else { break }
            cursor = next
        }
        return ticks
    }
}

/// The span one chart point stands for.
public enum ChartBucket: Sendable, Equatable {
    case day, week, month

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }
}

public enum SeriesTools {
    /// Items inside the range, input order kept.
    public static func filter<T>(_ items: [T], day: (T) -> Int, range: ChartRange, today: Int) -> [T] {
        items.filter { range.contains(day: day($0), today: today) }
    }

    /// One point per day, week or month: the highest item of each span, at its own date (the first one on a tie, so
    /// a record keeps its place). Input must be in date order; the output is too.
    public static func bucketMax<T>(
        _ items: [T], by bucket: ChartBucket, date: (T) -> Date, value: (T) -> Double, calendar: Calendar = .current
    ) -> [T] {
        let calendar = WeekPeriod.mondayCalendar(calendar)
        var out: [T] = []
        var currentStart: Date?
        for item in items {
            let start = calendar.dateInterval(of: bucket.component, for: date(item))?.start ?? date(item)
            if start == currentStart, let last = out.last {
                if value(item) > value(last) { out[out.count - 1] = item }
            } else {
                out.append(item)
                currentStart = start
            }
        }
        return out
    }

    /// Thins a long series to about `limit` points so a two-year history stays smooth to scroll: every bucket keeps
    /// its highest point, points flagged by `keep` (records) always survive, and the first and last point stay.
    public static func thin<T>(_ items: [T], limit: Int, value: (T) -> Double, keep: (T) -> Bool = { _ in false }) -> [T] {
        guard limit >= 2, items.count > limit else { return items }
        let bucket = Int((Double(items.count) / Double(limit)).rounded(.up))
        var out: [T] = []
        var index = 0
        while index < items.count {
            let slice = Array(items[index..<min(index + bucket, items.count)])
            var chosen = Set<Int>()
            if let best = slice.indices.max(by: { value(slice[$0]) < value(slice[$1]) }) { chosen.insert(best) }
            for position in slice.indices where keep(slice[position]) { chosen.insert(position) }
            if index == 0 { chosen.insert(0) }
            if index + bucket >= items.count { chosen.insert(slice.count - 1) }
            out += chosen.sorted().map { slice[$0] }
            index += bucket
        }
        return out
    }
}

// MARK: - e1RM series

/// One session of an exercise on the e1RM chart.
public struct ProgressPoint: Sendable, Equatable, Identifiable {
    public var day: Int
    public var date: Date
    public var e1rmKg: Double
    /// Highest e1RM up to this session (strictly above every earlier one).
    public var isRecord: Bool
    public var id: Int { day }
}

/// A stretch of the e1RM chart shaded as plateau.
public struct PlateauZone: Sendable, Equatable {
    public var startDay: Int
    public var endDay: Int

    public init(startDay: Int, endDay: Int) {
        self.startDay = startDay
        self.endDay = endDay
    }
}

public struct TrendPoint: Sendable, Equatable, Identifiable {
    public var day: Int
    public var date: Date
    public var e1rmKg: Double
    public var id: Int { day }
}

public struct ForecastBand: Sendable, Equatable, Identifiable {
    public var weeks: Double
    public var date: Date
    public var e1rmKg: Double
    public var low: Double
    public var high: Double
    public var id: Double { weeks }
}

/// The e1RM line of one range: its points, and the last point before the window that the line comes in from.
public struct ProgressChartSeries: Sendable, Equatable {
    public var points: [ProgressPoint]
    public var lead: ProgressPoint?
    public var window: DateInterval

    /// Mean of the shown points (the readout's "average").
    public var average: Double? { points.isEmpty ? nil : points.map(\.e1rmKg).reduce(0, +) / Double(points.count) }
}

public enum ProgressSeries {
    /// Marks record sessions (a new all-time best e1RM). The first session is the first record.
    public static func points(_ sessions: [ProgressAnalyzer.Session], calendar: Calendar = .current) -> [ProgressPoint] {
        var best = 0.0
        return sessions.sorted { $0.day < $1.day }.map { session in
            let record = session.e1rmKg > best + 1e-9
            best = max(best, session.e1rmKg)
            return ProgressPoint(
                day: Int(session.day), date: ScoreCalculator.date(ofDay: Int(session.day), calendar: calendar),
                e1rmKg: session.e1rmKg, isRecord: record
            )
        }
    }

    /// Health-style points for a range: each day's best e1RM; over weeks and months, the average of those daily
    /// bests. A point sits in the middle of its span and counts as a record if a record was set inside it.
    public static func chart(
        _ points: [ProgressPoint], range: ChartRange, now: Date, calendar: Calendar = .current
    ) -> ProgressChartSeries {
        let calendar = WeekPeriod.mondayCalendar(calendar)
        let window = range.window(endingAt: now, calendar: calendar)
        let daily = SeriesTools.bucketMax(points.sorted { $0.day < $1.day }, by: .day, date: \.date, value: \.e1rmKg, calendar: calendar)
        var spans: [(interval: DateInterval, items: [ProgressPoint])] = []
        for point in daily where point.date < window.end {
            let interval = calendar.dateInterval(of: range.bucket.component, for: point.date) ?? DateInterval(start: point.date, duration: 86_400)
            if spans.last?.interval == interval { spans[spans.count - 1].items.append(point) } else { spans.append((interval, [point])) }
        }
        let merged = spans.map { span in
            ProgressPoint(
                day: span.items[0].day,
                date: span.interval.start.addingTimeInterval(span.interval.duration / 2),
                e1rmKg: span.items.map(\.e1rmKg).reduce(0, +) / Double(span.items.count),
                isRecord: span.items.contains(where: \.isRecord)
            )
        }
        let inside = merged.filter { $0.date >= window.start }
        let lead = merged.last { $0.date < window.start }
        return ProgressChartSeries(points: inside, lead: lead, window: window)
    }

    /// The Theil–Sen trend as a straight (in log space) line over the trend window.
    public static func trendLine(_ trend: ProgressAnalyzer.Trend, window: ClosedRange<Int>, calendar: Calendar = .current) -> [TrendPoint] {
        guard trend.status == .ok, let fit = trend.fit, window.count > 1 else { return [] }
        return [window.lowerBound, window.upperBound].map { day in
            TrendPoint(day: day, date: ScoreCalculator.date(ofDay: day, calendar: calendar), e1rmKg: exp(fit.intercept + fit.slope * Double(day)))
        }
    }

    /// 4/8/12-week forecast anchored at the last session.
    public static func forecastBands(_ forecast: ProgressAnalyzer.Forecast, lastDay: Int, calendar: Calendar = .current) -> [ForecastBand] {
        guard forecast.status == .ok else { return [] }
        return forecast.points.map {
            ForecastBand(
                weeks: $0.weeks, date: ScoreCalculator.date(ofDay: lastDay + Int(($0.weeks * 7).rounded()), calendar: calendar),
                e1rmKg: $0.e1rmKg, low: $0.low, high: $0.high
            )
        }
    }

    /// Plateau stretches: the sessions at which the plateau test (over everything up to that session) reports a
    /// plateau, each widened back to the start of the test window, overlapping stretches merged.
    /// Only the newest `maxSessions` sessions are examined to keep this cheap on a two-year history.
    public static func plateauZones(_ sessions: [ProgressAnalyzer.Session], analyzer: ProgressAnalyzer, maxSessions: Int = 150) -> [PlateauZone] {
        let sorted = sessions.sorted { $0.day < $1.day }
        guard sorted.count >= 2 else { return [] }
        let windowDays = Int((analyzer.params.plateau.windowWeeks * 7).rounded())
        let firstIndex = max(0, sorted.count - maxSessions)
        var zones: [PlateauZone] = []
        for index in firstIndex..<sorted.count {
            let prefix = Array(sorted[0...index])
            guard analyzer.plateauAcrossDays(prefix).status == .plateau else { continue }
            let end = Int(sorted[index].day)
            let start = max(Int(sorted[0].day), end - windowDays)
            if let last = zones.last, start <= last.endDay {
                zones[zones.count - 1].endDay = max(last.endDay, end)
            } else {
                zones.append(PlateauZone(startDay: start, endDay: end))
            }
        }
        return zones
    }
}

// MARK: - Weekly volume

/// The coarse muscle groups of the stacked volume bars.
public enum VolumeBucket: String, Sendable, CaseIterable, Identifiable {
    case chest, back, shoulders, arms, legs, core

    public var id: String { rawValue }

    public static func bucket(for muscle: String) -> VolumeBucket? {
        switch muscle {
        case "chest": .chest
        case "lats", "middle_back", "lower_back", "traps", "neck": .back
        case "shoulders": .shoulders
        case "biceps", "triceps", "forearms": .arms
        case "quadriceps", "hamstrings", "glutes", "calves", "adductors", "abductors": .legs
        case "abdominals": .core
        default: nil
        }
    }
}

/// One 7-day window of training volume.
public struct WeekVolume: Sendable, Equatable, Identifiable {
    /// Last day of the window.
    public var endDay: Int
    public var date: Date
    /// Completed working sets (each counted once).
    public var totalSets: Int
    /// Sets per muscle group, see `VolumeSeries.groups`.
    public var buckets: [VolumeBucket: Double]
    public var id: Int { endDay }
}

public enum VolumeSeries {
    /// `weeks` consecutive 7-day windows ending on `endDay`, oldest first.
    public static func weekly(
        _ entries: [VolumeEntry], roles: [String: MuscleRoles], endDay: Int, weeks: Int, calendar: Calendar = .current
    ) -> [WeekVolume] {
        guard weeks > 0 else { return [] }
        return (0..<weeks).map { week in
            let last = endDay - 7 * (weeks - 1 - week)
            let range = (last - 6)...last
            let total = entries.filter { range.contains($0.day) }.reduce(0) { $0 + max(0, $1.sets) }
            return WeekVolume(
                endDay: last, date: ScoreCalculator.date(ofDay: last, calendar: calendar), totalSets: total,
                buckets: groups(entries, roles: roles, days: range)
            )
        }
    }

    /// Sets per muscle group. A set counts once for each group it trains, by its strongest part in it: 1 as a primary muscle, 0.5 as
    /// a secondary one. Added up muscle by muscle, two sets of squats would read as five for the legs.
    static func groups(_ entries: [VolumeEntry], roles: [String: MuscleRoles], days: ClosedRange<Int>) -> [VolumeBucket: Double] {
        var out: [VolumeBucket: Double] = [:]
        for entry in entries where days.contains(entry.day) && entry.sets > 0 {
            var share: [VolumeBucket: Double] = [:]
            for (muscle, weight) in roles[entry.exerciseId]?.weights ?? [:] {
                if let bucket = VolumeBucket.bucket(for: muscle) { share[bucket] = max(share[bucket] ?? 0, weight) }
            }
            for (bucket, weight) in share { out[bucket, default: 0] += weight * Double(entry.sets) }
        }
        return out
    }

    /// Change of the newest window against the one before it (percent); nil when there is nothing to compare.
    public static func change(_ weeks: [WeekVolume]) -> Double? {
        guard weeks.count >= 2, let previous = weeks.dropLast().last, previous.totalSets > 0, let current = weeks.last else { return nil }
        return Double(current.totalSets - previous.totalSets) / Double(previous.totalSets) * 100
    }
}

// MARK: - Training calendar

/// One day of the six-month calendar heat map.
public struct CalendarCell: Sendable, Equatable, Identifiable {
    public var day: Int
    public var date: Date
    /// Column: week index counted from the first week shown.
    public var week: Int
    /// Row: 0 = Monday.
    public var weekday: Int
    public var workouts: Int
    public var id: Int { day }
}

public enum FrequencyCalendar {
    /// Cells from the start of the week that holds `today − months` to `today`; `workouts` maps day number → finished
    /// workouts of that day.
    public static func cells(workouts: [Int: Int], today: Int, months: Int = 6, calendar: Calendar = .current) -> [CalendarCell] {
        let calendar = WeekPeriod.mondayCalendar(calendar)
        let todayDate = ScoreCalculator.date(ofDay: today, calendar: calendar)
        guard let startDate = calendar.date(byAdding: .month, value: -months, to: todayDate) else { return [] }
        let startDay = ScoreCalculator.dayNumber(startDate, calendar: calendar)
        let startWeekday = weekdayOffset(startDate, calendar: calendar)
        let firstDay = startDay - startWeekday
        return (firstDay...today).map { day in
            let offset = day - firstDay
            return CalendarCell(
                day: day, date: ScoreCalculator.date(ofDay: day, calendar: calendar), week: offset / 7, weekday: offset % 7,
                workouts: workouts[day] ?? 0
            )
        }
    }

    /// 0 for the calendar's first weekday … 6.
    static func weekdayOffset(_ date: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
    }

    /// Workouts per week from the first week with a workout through the last week shown; nil when there is none.
    /// Counting from the first trained week keeps an empty run-up from dragging the average down.
    public static func workoutsPerWeek(_ cells: [CalendarCell]) -> Double? {
        guard let first = cells.filter({ $0.workouts > 0 }).map(\.week).min(), let last = cells.map(\.week).max() else { return nil }
        return Double(cells.reduce(0) { $0 + $1.workouts }) / Double(last - first + 1)
    }

    /// Counts finished workouts per day number.
    public static func perDay(_ dates: [Date], calendar: Calendar = .current) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for date in dates { out[ScoreCalculator.dayNumber(date, calendar: calendar), default: 0] += 1 }
        return out
    }
}

// MARK: - Bodyweight and relative strength

public struct BodyweightPoint: Sendable, Equatable, Identifiable {
    public var day: Int
    public var date: Date
    public var weightKg: Double
    public var id: Int { day }

    public init(day: Int, date: Date, weightKg: Double) {
        self.day = day
        self.date = date
        self.weightKg = weightKg
    }
}

public struct RelativePoint: Sendable, Equatable, Identifiable {
    public var day: Int
    public var date: Date
    /// e1RM divided by the bodyweight of that time.
    public var ratio: Double
    public var id: Int { day }
}

public enum RelativeStrength {
    /// e1RM ÷ the newest bodyweight at or before the session; sessions before the first weigh-in use the first one.
    public static func series(_ points: [ProgressPoint], bodyweights: [BodyweightPoint]) -> [RelativePoint] {
        let weights = bodyweights.sorted { $0.day < $1.day }
        guard !weights.isEmpty else { return [] }
        return points.sorted { $0.day < $1.day }.compactMap { point in
            let weight = weights.last { $0.day <= point.day } ?? weights[0]
            guard weight.weightKg > 0 else { return nil }
            return RelativePoint(day: point.day, date: point.date, ratio: point.e1rmKg / weight.weightKg)
        }
    }
}

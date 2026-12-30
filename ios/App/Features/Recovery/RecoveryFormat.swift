import DataKit
import DesignSystem
import Foundation
import SwiftUI

/// What the figure of the Muscles page shows: how strong each muscle is, or how rested.
enum MuscleLens: String, CaseIterable, Identifiable {
    case strength, recovery
    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .strength: "recovery.lens.strength"
        case .recovery: "recovery.lens.recovery"
        }
    }
}

/// The words for a rest. It is an estimate, so a time is given to the hour and never sooner than calculated.
enum RecoveryFormat {
    static func ready(at date: Date, now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        let hour = roundedUp(date, calendar: calendar)
        var time = Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
        time.timeZone = calendar.timeZone
        let clock = hour.formatted(time)
        if calendar.isDate(hour, inSameDayAs: now) { return LocalizedText.text("recovery.time.today \(clock)", locale: locale) }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(hour, inSameDayAs: tomorrow) {
            return LocalizedText.text("recovery.time.tomorrow \(clock)", locale: locale)
        }
        var weekday = Date.FormatStyle().weekday(.wide).locale(locale)
        weekday.timeZone = calendar.timeZone
        return "\(hour.formatted(weekday)) \(clock)"
    }

    /// "Today", "Yesterday", "3 days ago": by the days of the calendar, not by hours.
    static func daysAgo(_ date: Date, now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = days < 2 ? .named : .numeric
        formatter.formattingContext = .beginningOfSentence
        return formatter.localizedString(from: DateComponents(day: -days))
    }

    static func roundedUp(_ date: Date, calendar: Calendar = .current) -> Date {
        guard let hour = calendar.dateInterval(of: .hour, for: date) else { return date }
        return date > hour.start ? hour.end : hour.start
    }
}

extension MuscleRecovery.State {
    var titleKey: LocalizedStringKey {
        switch self {
        case .ready: "recovery.state.ready"
        case .nearly: "recovery.state.nearly"
        case .resting: "recovery.state.resting"
        }
    }
}

extension RecoveryReport {
    /// How strongly each muscle is lit on the figure: the ones that still rest, most tired brightest.
    func intensities(at now: Date) -> [Muscle: Double] {
        Dictionary(uniqueKeysWithValues: resting(at: now).compactMap { name in
            guard let muscle = Muscle(rawValue: name), let recovery = muscles[name] else { return nil }
            // Bright enough to be told from a rested one until the last hour.
            return (muscle, 0.4 + 0.6 * (1 - recovery.share(at: now)))
        })
    }
}

/// What a program day meets today: which of its main muscles still rest, and a day that could be trained instead.
struct DayRecovery: Equatable {
    struct Alternative: Equatable {
        let routineId: UUID
        let dayId: UUID
        let name: String
    }

    var tired: [Muscle]
    var readyAt: Date?
    var alternative: Alternative?

    /// Nil when there is nothing to say: no training yet, or a day of the user's own exercises only.
    static func make(
        for day: RoutineDaySnapshot, in routines: [RoutineSnapshot], report: RecoveryReport, roles: [String: MuscleRoles], now: Date
    ) -> DayRecovery? {
        guard report.hasTraining else { return nil }
        func main(_ day: RoutineDaySnapshot) -> Set<String> {
            RecoveryReport.mainMuscles(of: day.exercises.map { (HistoryContext.id(of: $0.ref), $0.input.targetSets) }, roles: roles)
        }
        let muscles = main(day)
        guard !muscles.isEmpty else { return nil }
        let tired = report.tired(among: muscles, at: now)
        var result = DayRecovery(tired: tired.compactMap(Muscle.init(rawValue:)), readyAt: report.readyAt(tired, now: now))
        guard !tired.isEmpty else { return result }
        for routine in routines {
            for other in routine.days where other.id != day.id {
                let others = main(other)
                guard !others.isEmpty, report.tired(among: others, at: now).isEmpty else { continue }
                result.alternative = .init(routineId: routine.id, dayId: other.id, name: other.name.isEmpty ? routine.name : other.name)
                return result
            }
        }
        return result
    }
}

extension AppContainer {
    /// Whether the muscles of one day are ready, for its own page.
    func dayRecovery(for day: RoutineDaySnapshot, now: Date = Date()) async -> DayRecovery? {
        guard let modelContainer, let userId = await currentUser()?.id else { return nil }
        let stats = TrainingStats(modelContainer: modelContainer, clock: { now })
        let report = await stats.recovery(userId: userId)
        guard report.hasTraining else { return nil }
        return DayRecovery.make(for: day, in: [], report: report, roles: await stats.muscleRoles(), now: now)
    }
}

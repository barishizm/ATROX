import DataKit
import Foundation

/// "Today: Push" on the days of the plan, at a time the person chose. Off until they turn it on. It never counts missed
/// days: a day that was trained already stays quiet, and after two weeks without opening the app the reminders end.
enum TrainingReminder {
    static let enabledKey = "trainingReminder.enabled"
    static let hourKey = "trainingReminder.hour"
    static let minuteKey = "trainingReminder.minute"
    static let defaultHour = 17
    static let horizon = 14

    static func isEnabled(_ defaults: UserDefaults = .device) -> Bool { defaults.bool(forKey: enabledKey) }
    static func hour(_ defaults: UserDefaults = .device) -> Int { defaults.object(forKey: hourKey) as? Int ?? defaultHour }
    static func minute(_ defaults: UserDefaults = .device) -> Int { defaults.integer(forKey: minuteKey) }

    private static let idPrefix = "training-reminder-"
    static func id(_ offset: Int) -> String { idPrefix + String(offset) }
    static func isReminder(_ id: String) -> Bool { id.hasPrefix(idPrefix) }

    /// A weekday of the plan; without a program only the day itself is known.
    struct Day: Equatable {
        var name: String?
        var exercises = 0
        var minutes = 0
    }

    /// The days of the week that are trained, by `Calendar` weekday: the program's, else the ones from the profile.
    static func week(plan: [Int: UUID], routines: [RoutineSnapshot], trainingDays: [Int]) -> [Int: Day] {
        var week: [Int: Day] = [:]
        for (weekday, id) in plan {
            for routine in routines {
                guard let day = routine.days.first(where: { $0.id == id }), !day.exercises.isEmpty else { continue }
                week[weekday] = Day(
                    name: day.name.isEmpty ? routine.name : day.name, exercises: day.exercises.count, minutes: RoutineDayView.estimatedMinutes(day)
                )
            }
        }
        return week.isEmpty ? Dictionary(uniqueKeysWithValues: Set(trainingDays).map { ($0, Day()) }) : week
    }

    static func days(chosen: [Int]?, weeklyFrequency: Int) -> [Int] {
        if let chosen, !chosen.isEmpty { return chosen }
        return TrainingWeek.suggested(weeklyFrequency)
    }

    /// Offset from today (0…13) → what is said that day.
    static func notifications(
        week: [Int: Day], trainedToday: Bool, now: Date, hour: Int, minute: Int, calendar: Calendar, locale: Locale
    ) -> [Int: LocalNotification] {
        var result: [Int: LocalNotification] = [:]
        let today = calendar.startOfDay(for: now)
        for offset in 0..<horizon where !(offset == 0 && trainedToday) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date), fire > now,
                  let day = week[calendar.component(.weekday, from: date)] else { continue }
            let title = day.name.map { LocalizedText.text("reminder.training.title \($0)", locale: locale) }
                ?? LocalizedText.text("reminder.training.title.any", locale: locale)
            let body = switch day.exercises {
            case 0: LocalizedText.text("reminder.training.body.any", locale: locale)
            case 1: LocalizedText.text("reminder.training.body.one \(day.minutes)", locale: locale)
            default: LocalizedText.text("reminder.training.body \(day.exercises) \(day.minutes)", locale: locale)
            }
            result[offset] = LocalNotification(id: id(offset), title: title, body: body, fireDate: fire, followsClock: true)
        }
        return result
    }
}

extension AppContainer {
    /// Writes the next two weeks anew: after a workout, a changed plan or setting, and whenever the app is opened or left.
    func rescheduleTrainingReminders(notifications: any NotificationService = UserNotificationService()) async {
        var planned: [Int: LocalNotification] = [:]
        if TrainingReminder.isEnabled(), let modelContainer, let user = await currentUser(), await notifications.authorizationStatus() == .authorized {
            let routines = (try? await SwiftDataRoutineRepository(modelContainer: modelContainer).all(userId: user.id)) ?? []
            let finished = (try? await SwiftDataWorkoutRepository(modelContainer: modelContainer).finishedDates(userId: user.id)) ?? []
            let now = Date()
            planned = TrainingReminder.notifications(
                week: TrainingReminder.week(plan: planStore(for: user.id).dayByWeekday, routines: routines, trainingDays: await plannedTrainingDays()),
                trainedToday: finished.contains { Calendar.current.isDate($0, inSameDayAs: now) } || workoutSession?.phase == .active,
                now: now, hour: TrainingReminder.hour(), minute: TrainingReminder.minute(), calendar: .current, locale: language.effectiveLocale()
            )
        }
        for offset in 0..<TrainingReminder.horizon {
            if let notification = planned[offset] { try? await notifications.schedule(notification) } else {
                await notifications.cancel(id: TrainingReminder.id(offset))
            }
        }
    }
}

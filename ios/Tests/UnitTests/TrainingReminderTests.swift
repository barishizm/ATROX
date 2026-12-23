import DataKit
import Foundation
import Testing

@testable import ATROX

/// "Today: Push": on the days of the plan, at the chosen time, never on a day that was trained.
@Suite struct TrainingReminderTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()
    /// Friday, 15 January 2027, 11:00 in Istanbul.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let push = TrainingReminder.Day(name: "Push", exercises: 5, minutes: 50)

    private func planned(
        _ week: [Int: TrainingReminder.Day], trainedToday: Bool = false, hour: Int = 17, locale: String = "en"
    ) -> [Int: LocalNotification] {
        TrainingReminder.notifications(
            week: week, trainedToday: trainedToday, now: now, hour: hour, minute: 30, calendar: calendar, locale: Locale(identifier: locale)
        )
    }

    @Test func thePlanDecidesTheDays() throws {
        let friday = calendar.component(.weekday, from: now)
        let result = planned([friday: push, friday % 7 + 1: push])
        #expect(result.keys.sorted() == [0, 1, 7, 8], "two weeks, then silence")
        let first = try #require(result[0])
        #expect(calendar.dateComponents([.hour, .minute], from: first.fireDate) == DateComponents(hour: 17, minute: 30))
        #expect(calendar.isDate(first.fireDate, inSameDayAs: now) && first.title.contains("Push"))
        #expect(TrainingReminder.isReminder(first.id) && !TrainingReminder.isReminder("rest-timer"))
    }

    @Test func aTrainedDayStaysQuietAndSoDoesAPastHour() {
        let friday = calendar.component(.weekday, from: now)
        #expect(planned([friday: push], trainedToday: true).keys.sorted() == [7])
        #expect(planned([friday: push], hour: 9).keys.sorted() == [7])
        #expect(planned([:]).isEmpty)
    }

    /// Older profiles hold a number of days; the reminder uses the days that "Edit profile" shows for it.
    @Test func aNumberOfDaysIsEnough() {
        #expect(TrainingReminder.days(chosen: [], weeklyFrequency: 3) == TrainingWeek.suggested(3))
        #expect(TrainingReminder.days(chosen: [1, 7], weeklyFrequency: 3) == [1, 7])
    }

    @Test func oneExerciseIsNotSeveral() {
        let friday = calendar.component(.weekday, from: now)
        let one = planned([friday: TrainingReminder.Day(name: "Pull", exercises: 1, minutes: 12)])[0]
        #expect(one?.body.contains("1 exercise,") == true && one?.followsClock == true)
    }

    @Test func bothLanguagesSaySomething() {
        let friday = calendar.component(.weekday, from: now)
        for day in [push, TrainingReminder.Day()] {
            let texts = ["en", "tr"].compactMap { planned([friday: day], locale: $0)[0] }
            #expect(texts.count == 2 && texts[0].title != texts[1].title && texts[0].body != texts[1].body)
            #expect(texts.allSatisfy { !$0.title.contains("reminder.training") && !$0.body.contains("reminder.training") })
        }
    }

    @Test func theProfilesDaysCountUntilThereIsAProgram() async throws {
        let days = TrainingReminder.week(plan: [:], routines: [], trainingDays: [2, 4, 4])
        #expect(days == [2: TrainingReminder.Day(), 4: TrainingReminder.Day()])
        let user = UUID()
        let repository = SwiftDataRoutineRepository(modelContainer: try DataStore.inMemory())
        let made = try await repository.create(name: "Program", notes: nil, userId: user)
        let day = try await repository.addDay(routineId: made.id, name: "Push")
        let routine = try #require(try await repository.routine(id: made.id))
        #expect(routine.days.map(\.id) == [day.id])
        let empty = TrainingReminder.week(plan: [3: day.id], routines: [routine], trainingDays: [6])
        #expect(empty == [6: TrainingReminder.Day()], "an empty day is no training")
    }
}

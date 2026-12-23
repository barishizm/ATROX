@testable import DataKit
import Foundation
import Testing

/// Every expected number is worked out by hand from docs/BESLENME-BILIMI.md ("Haftalık değerlendirme").
@Suite struct EnergyCheckInTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    /// 15 January 2027, 08:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var today: Date { calendar.startOfDay(for: now) }

    private func input(age: Int = 30, weight: Double = 80, learned: Double? = nil) -> EnergyPlanner.Input {
        .init(
            sex: .male, ageYears: age, heightCm: 180, weightKg: weight, everyday: .sedentary, training: .init(minutesPerWeek: 240, isMeasured: true),
            learned: learned
        )
    }

    private func record(_ input: EnergyPlanner.Input, direction: WeightDirection = .lose) -> TargetRecord {
        let plan = WeightPlan(direction: direction, goalWeightKg: direction == .lose ? 70 : nil)
        return TargetRecord(
            plan: plan, startWeightKg: input.weightKg, startedAt: now.addingTimeInterval(-60 * 86_400),
            basis: .init(input: input, values: EnergyPlanner.plan(for: input, wanting: plan).values)
        )
    }

    private func look(
        _ record: TargetRecord, calories: Double = 2000, days: Int = 28, kgPerDay: Double = -0.05, every step: Int = 1,
        person: EnergyPlanner.Input? = nil
    ) -> EnergyCheckIn {
        let eaten = (1...days).map { (at: today.addingTimeInterval(Double(-$0) * 86_400 + 43_200), calories: calories) }
        let weighIns = stride(from: 28, through: 0, by: -step).map {
            EnergyCheckIn.WeighIn(date: today.addingTimeInterval(Double(-$0) * 86_400), kg: record.basis.input.weightKg - kgPerDay * Double($0))
        }
        return EnergyCheckIn(record: record, person: person ?? record.basis.input, eaten: eaten, weighIns: weighIns, today: now, calendar: calendar)
    }

    @Test func whatWasEatenAndWhatTheScaleDidGiveTheEnergyUsed() throws {
        let result = try #require(look(record(input())).result)
        #expect(abs(result.measured - 2385) < 0.5) // 2000 + 0.05 kg × 7700
        #expect(abs(result.margin - 134) < 1) // 1.96 × 0.4 kg ÷ √2030 × 7700
        #expect(abs(result.weeklyChangeKg + 0.35) < 0.001)
        // The formula says 2606; 94 % of the gap would be 207, one step takes 150 at most.
        #expect(result.learned == -150)
        #expect(result.plan.values.calories == 1970) // (2606 − 150) × 0.8
        #expect(result.changesTarget && !result.isLosingTooFast)
        #expect(abs(result.plan.maintenance - 2456.3) < 0.1)
    }

    @Test func aSecondLookGoesOnFromTheFirst() throws {
        let result = try #require(look(record(input(learned: -150))).result)
        #expect(result.learned == -210)
    }

    @Test func recordsThatAgreeChangeNothing() throws {
        let result = try #require(look(record(input()), calories: 2221).result) // 2221 + 385 = 2606
        #expect(result.learned == 0 && !result.changesTarget)
    }

    @Test func losingTooFastGivesFoodBack() throws {
        let result = try #require(look(record(input()), calories: 2090, kgPerDay: -0.13).result) // 0.91 kg a week at 80 kg
        #expect(result.isLosingTooFast)
        #expect(result.learned == 250 && result.plan.values.calories > 2090)
    }

    /// 1300 kcal and 0.91 kg a week: measured 2301, less than the formula says. The answer is still not "eat less".
    @Test func losingTooFastNeverLowersTheTarget() throws {
        let result = try #require(look(record(input()), calories: 1300, kgPerDay: -0.13).result)
        #expect(result.isLosingTooFast && result.measured < 2606)
        #expect(result.learned == 0 && !result.changesTarget)
    }

    @Test func underEighteenACorrectionOnlyGoesUp() throws {
        let record = record(input(age: 17, learned: 250), direction: .maintain)
        let result = try #require(look(record, calories: 2600, kgPerDay: 0).result)
        #expect(result.learned == 250 && result.isHeld)
    }

    /// The record is only rewritten when the target moves by 50 kcal, so a birthday can be missing in it.
    @Test func todaysPersonCountsAndNotTheOneInTheRecord() throws {
        let record = record(input(age: 18), direction: .maintain)
        #expect(try #require(look(record, calories: 2300, kgPerDay: 0).result).learned < 0)
        let corrected = try #require(look(record, calories: 2300, kgPerDay: 0, person: input(age: 17)).result)
        #expect(corrected.learned == 0 && corrected.input.ageYears == 17)
    }

    @Test func aReachedGoalStartsTheWaitAnew() throws {
        var record = record(input(weight: 71))
        record = try #require(TargetKeeper.updated(record, input: input(weight: 70), now: now.addingTimeInterval(-10 * 86_400)))
        #expect(record.hasReachedGoal && record.basis.turnedAt == now.addingTimeInterval(-10 * 86_400))
        #expect(look(record).days.count == 3, "the week in which water comes back is left out")
        #expect(EnergyCheckIn.nextDate(for: record) == now.addingTimeInterval(25 * 86_400))
    }

    @Test func aMorningOnTheScaleIsOneWeighIn() {
        var mornings: [EnergyCheckIn.WeighIn] = []
        for day in [22.0, 1.0] {
            for step in [0.0, 1.0, 2.0, 3.0] {
                let seconds: TimeInterval = step * 600 - day * 86_400
                mornings.append(.init(date: today.addingTimeInterval(seconds), kg: 80 + step * 0.2))
            }
        }
        let record = record(input())
        let look = EnergyCheckIn(record: record, person: record.basis.input, eaten: [], weighIns: mornings, today: now, calendar: calendar)
        #expect(look.weighIns.count == 2 && look.weighIns.allSatisfy { abs($0.kg - 80.3) < 0.001 })
    }

    /// Learned with four planned hours a week, then the log says one: the whole day stays what was measured.
    @Test func loggedTrainingInPlaceOfThePlannedOneIsNotCountedTwice() {
        var planned = input(learned: -150)
        planned.training = TrainingLoad(minutesPerWeek: 240, isMeasured: false)
        var today = input()
        today.training = TrainingLoad(minutesPerWeek: 60, isMeasured: true)
        let next = today.keeping(planned)
        #expect(abs(EnergyPlanner.maintenance(next) - EnergyPlanner.maintenance(planned)) < 0.01)
        #expect(today.keeping(next) == next, "only once")
    }

    @Test func nothingIsTakenAwayUnderEighteenOrAtALowWeight() throws {
        for person in [input(age: 17), input(weight: 58)] {
            let record = record(person, direction: .maintain)
            let result = try #require(look(record, calories: 1700, kgPerDay: 0).result)
            #expect(result.learned == 0 && result.plan.values == record.basis.values)
        }
        #expect(EnergyPlanner.floor(input(age: 17, learned: -400)) == EnergyPlanner.floor(input(age: 17)))
    }

    @Test func theCorrectionHasALimitAndTheTargetItsFloor() {
        let plan = EnergyPlanner.plan(for: input(learned: -2000), wanting: .init(direction: .lose, pace: .fast))
        #expect(abs(plan.learned + 521.3) < 0.1) // a fifth of 2606
        #expect(plan.values.calories >= plan.floor && plan.floor == 1780)
    }

    @Test func itSaysWhatIsMissing() {
        let record = record(input())
        #expect(look(record, days: 9, every: 7).missing == [.days(have: 9), .weighIns(have: 5)])
        let early = EnergyCheckIn(
            record: record, person: record.basis.input, eaten: (1...20).map { (at: today.addingTimeInterval(Double(-$0) * 86_400), calories: 2000) },
            weighIns: (0..<10).map { .init(date: today.addingTimeInterval(Double(-$0) * 86_400), kg: 80) }, today: now, calendar: calendar
        )
        #expect(early.missing == [.span] && early.result == nil)
    }

    @Test func aJumpingScaleIsNoLine() {
        let record = record(input())
        let weighIns = (0...9).map { EnergyCheckIn.WeighIn(date: today.addingTimeInterval(Double(-$0 * 3) * 86_400), kg: $0.isMultiple(of: 2) ? 82 : 78) }
        let look = EnergyCheckIn(
            record: record, person: record.basis.input, eaten: (1...28).map { (at: today.addingTimeInterval(Double(-$0) * 86_400), calories: 2000) },
            weighIns: weighIns, today: now, calendar: calendar
        )
        #expect(look.missing == [.uncertain])
    }

    /// Twice a week is enough, once a week is not: the page asks for no more than the sums need.
    @Test func twoWeighInsAWeekAreEnough() {
        #expect(look(record(input()), every: 3).missing.isEmpty)
        #expect(look(record(input()), every: 4).missing.isEmpty)
    }

    @Test func aHalfLoggedDayIsLeftOutUntilThePersonSaysOtherwise() throws {
        let record = record(input()) // target 2090: under 1129 a day looks unfinished
        var eaten = (2...28).map { (at: today.addingTimeInterval(Double(-$0) * 86_400), calories: 2000.0) }
        eaten.append((at: today.addingTimeInterval(-86_400), calories: 600))
        eaten.append((at: now, calories: 5000))
        var look = EnergyCheckIn(record: record, person: record.basis.input, eaten: eaten, weighIns: [], today: now, calendar: calendar)
        #expect(look.days.count == 28 && look.countedDays.count == 27, "today is not over and does not count")
        let light = try #require(look.days.last)
        #expect(light.calories == 600 && !light.counts)
        let fresh = look
        look.toggle(light.date)
        #expect(look.countedDays.count == 28)
        #expect(fresh.keepingChoices(of: look).countedDays.count == 28, "a weigh-in in between does not undo the choice")
        #expect(fresh.keepingChoices(of: nil).countedDays.count == 27)
    }

    @Test func theFirstLookWaitsForTheWaterAndFourWeeks() {
        var record = record(input())
        #expect(EnergyCheckIn.nextDate(for: record) == record.startedAt.addingTimeInterval(35 * 86_400))
        record.basis.checkedAt = now
        #expect(EnergyCheckIn.nextDate(for: record) == now.addingTimeInterval(7 * 86_400))
    }

    @Test func theFirstWeekOfAPlanIsNotCounted() {
        var record = record(input())
        record.startedAt = now.addingTimeInterval(-20 * 86_400)
        let look = look(record)
        #expect(look.days.count == 13 && look.weighIns.allSatisfy { $0.date >= today.addingTimeInterval(-13 * 86_400) })
        record.startedAt = now
        #expect(self.look(record).days.isEmpty && self.look(record).result == nil)
    }

    @Test func oneCorrectionAWeek() {
        let first = record(input())
        let used = first.checked(look(first).result, at: now.addingTimeInterval(-3 * 86_400))
        #expect(look(used).missing == [.wait(until: now.addingTimeInterval(4 * 86_400))])
        // Keeping the old target is no correction: minds may change the same day.
        #expect(look(first.checked(nil, at: now)).result != nil)
    }

    @Test func whatWasLearntStaysWithThePlan() throws {
        let record = record(input())
        let checked = record.checked(look(record).result, at: now)
        #expect(checked.basis.input.learned == -150 && checked.basis.values.calories == 1970 && checked.basis.checkedAt == now)
        #expect(checked.energy.values == checked.basis.values)
        #expect(DiaryLogLimits.isValid(checked.log) && TargetRecord(checked.log) == checked)
        // Later the weight moves: the profile knows nothing of the correction, the record does.
        let moved = try #require(TargetKeeper.updated(checked, input: input(weight: 74), now: now))
        #expect(moved.basis.input.learned == -150 && moved.basis.checkedAt == now)
        #expect(record.checked(nil, at: now).basis.values == record.basis.values)
    }

    @Test func caloriesAreReadPerEntry() async throws {
        let user = UUID()
        let repository = SwiftDataNutritionRepository(modelContainer: try DataStore.inMemory())
        for kcal in [300.0, 500] {
            _ = try await repository.add(FoodEntryInput(eatenAt: now, meal: .lunch, name: "Rice", calories: kcal, source: .manual), userId: user)
        }
        let read = try await repository.eatenCalories(userId: user, from: today, to: now.addingTimeInterval(1))
        #expect(read.map(\.calories).reduce(0, +) == 800)
        #expect(try await repository.eatenCalories(userId: UUID(), from: today, to: now.addingTimeInterval(1)).isEmpty)
    }
}

import DataKit
import DesignSystem
import Foundation
import Testing

@testable import ATROX

@MainActor
struct RecapModelTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func model(sessions: Int = 4, kg: Double = 100, muscles: [Muscle: Double] = [.chest: 1]) -> RecapModel {
        let start = utc.date(from: DateComponents(year: 2026, month: 5, day: 4, hour: 18))!
        let workouts = (0..<sessions).map { index in
            RecapWorkout(startedAt: start.addingTimeInterval(Double(index) * 604_800), duration: 3_600, lifts: [
                .init(exerciseId: "bench", sets: [SetInput(weightKg: kg + Double(index) * 5, reps: 5, setType: .working, isCompleted: true)]),
                .init(exerciseId: "row", sets: [SetInput(weightKg: kg, reps: 5, setType: .working, isCompleted: true)]),
            ])
        }
        let recap = TrainingRecapBuilder.build(
            period: .containing(start, kind: .year, calendar: utc), workouts: workouts, roles: [:], calendar: utc
        )
        return RecapModel(
            recap: recap, names: ["bench": "Bench", "row": "Row"], roles: muscles, art: .push, unit: .kilograms,
            locale: Locale(identifier: "en_US"), calendar: utc
        )
    }

    @Test func pagesWithNothingToSayAreLeftOut() {
        #expect(model().pages == [.cover, .days, .volume, .favourites, .gain, .muscles, .ending])
        #expect(model(sessions: 1, muscles: [:]).pages == [.cover, .days, .volume, .favourites, .ending])
    }

    @Test func timeTurnsThePagesAndTheLastOneStays() {
        let model = model()
        model.tick(RecapModel.pageDuration / 2)
        #expect(model.index == 0 && model.progress == 0.5)
        model.tick(RecapModel.pageDuration / 2)
        #expect(model.index == 1 && model.progress == 0)
        for _ in 0..<20 { model.next() }
        model.tick(100)
        #expect(model.isLast && model.page == .ending)
        model.restart()
        #expect(model.index == 0)
    }

    @Test func goingBackFirstRestartsThePage() {
        let model = model()
        model.next()
        model.tick(RecapModel.pageDuration / 2)
        model.back()
        #expect(model.index == 1 && model.progress == 0)
        model.back()
        #expect(model.index == 0)
    }

    @Test func theShareCardCarriesTheTotal() {
        let content = model().shareContent
        #expect(content.kind == .recap && content.title == "2026")
        #expect(content.headline == "4,150 kg")
    }
}

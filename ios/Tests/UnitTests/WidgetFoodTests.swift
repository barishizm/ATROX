import DataKit
import Foundation
import Testing

@testable import ATROX

private let user = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
private let other = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
private let noon = Date(timeIntervalSince1970: 1_800_014_400)

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func makeDefaults() -> UserDefaults {
    let name = "widget-food-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

private func food(eaten: Int = 1500, target: Int? = 2000, water: Double = 1000, ounces: Bool = false) -> WidgetFood {
    WidgetFood(
        userId: user, day: utc.startOfDay(for: noon), eatenKcal: eaten, targetKcal: target, proteinG: 90, proteinTargetG: 120,
        waterMl: water, waterGoalMl: 2500, cupMl: 200, usesOunces: ounces
    )
}

@Suite struct WidgetFoodTests {
    @Test func theDayCountsOnlyUntilMidnight() {
        #expect(food().seen(at: noon, calendar: utc) == food())
        let tomorrow = food().seen(at: noon.addingTimeInterval(86_400), calendar: utc)
        #expect(tomorrow.eatenKcal == 0)
        #expect(tomorrow.proteinG == 0)
        #expect(tomorrow.waterMl == 0)
        #expect(tomorrow.targetKcal == 2000)
        #expect(tomorrow.waterGoalMl == 2500)
    }

    @Test func leftTurnsNegativeAboveTheTarget() {
        #expect(food(eaten: 1500).leftKcal == 500)
        #expect(food(eaten: 2100).leftKcal == -100)
        #expect(food(eaten: 2100).progress == 1)
        #expect(food(target: nil).leftKcal == nil)
        #expect(food(target: nil).progress == 0)
    }

    @Test func waitingWaterCountsForItsPersonAndDayOnly() {
        let taps = [
            WaterTap(userId: user, ml: 200, at: noon), WaterTap(userId: user, ml: 200, at: noon.addingTimeInterval(60)),
            WaterTap(userId: other, ml: 500, at: noon), WaterTap(userId: user, ml: 750, at: noon.addingTimeInterval(-86_400)),
        ]
        #expect(food().adding(taps, calendar: utc).waterMl == 1400)
    }

    @Test func waterIsWrittenInTheUnitOfThePerson() {
        let english = Locale(identifier: "en_US")
        #expect(food(water: 1250).waterText(locale: english) == "1.25 / 2.5 L")
        #expect(food(water: 1250).waterText(locale: Locale(identifier: "tr_TR")) == "1,25 / 2,5 L")
        #expect(food(water: 1000, ounces: true).waterText(locale: english) == "34 / 85 fl oz")
        #expect(food().cupText(locale: english) == "+200 ml")
    }

    @Test func writingTheSameNumbersAgainDoesNotAskForAReload() {
        let store = WidgetFoodStore(defaults: makeDefaults())
        #expect(store.read() == nil)
        #expect(store.write(food()))
        #expect(!store.write(food()))
        #expect(store.write(food(water: 1200)))
        store.clear()
        #expect(store.read() == nil)
    }
}

@Suite struct WaterInboxTests {
    @Test func everyPressWaitsUntilItIsRemoved() {
        let inbox = WaterInbox(defaults: makeDefaults())
        let second = WaterTap(userId: user, ml: 330, at: noon.addingTimeInterval(60))
        let first = WaterTap(userId: user, ml: 200, at: noon)
        inbox.post(second)
        inbox.post(first)
        #expect(inbox.waiting() == [first, second])
        inbox.remove(first)
        #expect(inbox.waiting() == [second])
        inbox.clear()
        #expect(inbox.waiting().isEmpty)
    }
}

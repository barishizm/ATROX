import DesignSystem
import Foundation
import Testing

@testable import ATROX

@Suite struct MuscleListTests {
    @Test func onlyTheFirstNameKeepsItsCapital() {
        let muscles: [Muscle] = [.chest, .triceps]
        let turkish = Locale(identifier: "tr")
        let phrase = muscles.phrase(locale: turkish)
        #expect(phrase.hasPrefix(Muscle.chest.localizedName(locale: turkish)))
        #expect(phrase.hasSuffix(Muscle.triceps.localizedName(locale: turkish).lowercased(with: turkish)))
        #expect([Muscle]().phrase(locale: turkish).isEmpty)
    }

    /// The bars are named by the day their seven days begin, not by "−3".
    @Test func aBarOfTheWeeklyChartIsNamedByItsFirstDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 20)))
        let turkish = Locale(identifier: "tr_TR")
        #expect(MuscleFormat.weekStart(weeksAgo: 0, now: now, locale: turkish, calendar: calendar) == "22 Ara")
        #expect(MuscleFormat.weekStart(weeksAgo: 3, now: now, locale: turkish, calendar: calendar) == "1 Ara")
    }
}

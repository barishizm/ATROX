@testable import ATROX
import Foundation
import Testing

@Suite struct ProfileDaysTests {
    /// An iPhone SE, an iPhone 14, a Pro Max and the widest column of the profile.
    @Test(arguments: [(291.0, 16), (306, 17), (356, 20), (476, 26)])
    func wholeWeeksFillTheWidth(width: Double, weeks: Int) {
        let grid = DotGrid(width: width)
        #expect(grid.visible == weeks)
        #expect(abs(grid.length(weeks) - width) < 0.001)
        #expect(grid.side >= 14 && grid.side < 15.5)
    }

    @Test func aPageWithoutWidthDrawsNothing() {
        #expect(DotGrid(width: 0).side == 0 && DotGrid(width: -20).length(7) == 0)
    }

    @Test func everyDayHasItsWords() {
        let keys = [(true, true), (true, false), (false, true), (false, false)].map { ProfileDays.key(hasWorkout: $0.0, hasFood: $0.1) }
        #expect(Set(keys).count == 4)
        for language in ["tr", "en"] {
            for key in keys { #expect(LocalizedText.string(key, locale: Locale(identifier: language)) != key) }
        }
    }
}

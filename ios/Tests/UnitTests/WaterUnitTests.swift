import Foundation
import Testing

@testable import ATROX

struct WaterUnitTests {
    private let en = Locale(identifier: "en_US")

    @Test func peopleWhoUsePoundsReadFluidOunces() {
        let unit = WaterUnit(weightUnit: .pounds)
        #expect(unit.cupsMl.map { unit.cup(ml: $0, locale: en) } == ["8 fl oz", "12 fl oz", "16.9 fl oz", "24 fl oz"])
        #expect(unit.total(ml: 2500, locale: en) == "85 fl oz")
    }

    @Test func everyoneElseReadsLiters() {
        let unit = WaterUnit(weightUnit: nil)
        #expect(unit.cupsMl.map { unit.cup(ml: $0, locale: en) } == ["200 ml", "330 ml", "500 ml", "750 ml"])
        #expect(WaterUnit(weightUnit: .kilograms).total(ml: 2750, locale: Locale(identifier: "tr_TR")) == "2,75 L")
    }
}

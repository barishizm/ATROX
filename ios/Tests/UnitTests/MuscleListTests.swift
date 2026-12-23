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
}

@testable import DesignSystem
import Testing

@Suite struct PopulationFieldTests {
    @Test func theCrowdIsOneHundredPeopleInASymmetricCurve() {
        #expect(PopulationField.columns.reduce(0, +) == 100)
        #expect(PopulationField.columns == PopulationField.columns.reversed())
        #expect(PopulationField.positions.count == 100)
    }

    @Test func passedIsTheRoundedScoreAndAlwaysLeavesTheUsersDot() {
        #expect(PopulationField.passed(62.4) == 62)
        #expect(PopulationField.passed(62.5) == 63)
        #expect(PopulationField.passed(0) == 0)
        #expect(PopulationField.passed(100) == 99)
        #expect(PopulationField.passed(-5) == 0)
        #expect(PopulationField.passed(.nan) == 0)
    }

    @Test func dotsRunFromTheWeakestColumnToTheStrongest() {
        let columns = PopulationField.positions.map(\.column)
        #expect(columns == columns.sorted())
    }
}

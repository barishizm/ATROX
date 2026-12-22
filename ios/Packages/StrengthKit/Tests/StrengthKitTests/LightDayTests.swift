import Foundation
@testable import StrengthKit
import Testing

@Suite("Plateau with light days")
struct LightDayTests {
    private func analyzer() throws -> ProgressAnalyzer {
        ProgressAnalyzer(params: try EmbeddedModelBundle.model().params.progress)
    }

    /// Ten weeks; `sizes` are the days of a week relative to the heavy one, `step` is added every two weeks.
    private func weeks(_ sizes: [Double], step: Double) -> [ProgressAnalyzer.Session] {
        (0..<10).flatMap { (week: Int) -> [ProgressAnalyzer.Session] in
            let heavy: Double = 100 + Double(week / 2) * step
            return sizes.enumerated().map { (index: Int, size: Double) -> ProgressAnalyzer.Session in
                let day = Double(week * 7 + index * 2)
                return ProgressAnalyzer.Session(day: day, e1rmKg: heavy * size)
            }
        }
    }

    @Test(arguments: [[1, 0.85], [1, 0.9, 0.8], [1, 0.8, 1]])
    func aClimbWithLightDaysIsNotAPlateau(sizes: [Double]) throws {
        #expect(try analyzer().plateauAcrossDays(weeks(sizes, step: 2.5)).status == .progressing)
    }

    @Test func sessionBySessionALightDayHidesTheClimb() throws {
        #expect(try analyzer().plateau(weeks([1, 0.85], step: 2.5)).status == .plateau)
    }

    @Test(arguments: [[1, 0.85], [1, 0.9, 0.8], [1, 1]])
    func aStallIsStillAStall(sizes: [Double]) throws {
        #expect(try analyzer().plateauAcrossDays(weeks(sizes, step: 0)).status == .plateau)
    }

    @Test func oneGoodDayDoesNotEndAStall() throws {
        var flat = weeks([1, 1], step: 0)
        flat[14].e1rmKg = 103
        #expect(try analyzer().plateauAcrossDays(flat).status == .plateau)
    }

    @Test func trainingWithoutLightDaysIsLeftAsItIs() {
        let sessions = weeks([1, 0.97, 0.95], step: 2.5)
        #expect(ProgressAnalyzer.levelingLightDays(sessions) == sessions)
    }
}

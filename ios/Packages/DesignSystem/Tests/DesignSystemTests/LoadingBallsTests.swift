@testable import DesignSystem
import Foundation
import Testing

@Suite("Loading balls")
struct LoadingBallsTests {
    @Test func theTriangleOpensAndClosesInOneRound() {
        #expect(abs(BallsTriangle.spread(at: 0)) < 1e-6)
        #expect(abs(BallsTriangle.spread(at: BallsTriangle.leg) - 1) < 1e-6)
        #expect(abs(BallsTriangle.spread(at: 2 * BallsTriangle.leg)) < 1e-6)
    }

    @Test func aTurnNeverGoesBack() {
        let steps = (0..<200).map { BallsTriangle.turn(at: BallsTriangle.leg * Double($0) / 200) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(steps.allSatisfy { (0...1).contains($0) })
    }

    @Test func theBallsJumpOneAfterTheOther() {
        // The middle of a jump: half of the three beats it lasts.
        let peak = BallsBouncing.beat * 1.5
        for index in 0..<BallsBouncing.count {
            let time = peak + Double(index) * BallsBouncing.beat
            let lifts = (0..<BallsBouncing.count).map { BallsBouncing.lift(of: $0, at: time) }
            #expect(lifts.max() == lifts[index])
            #expect(lifts[index] > 0.5)
        }
    }

    @Test func aBallStaysWithinItsTravel() {
        for step in 0..<300 {
            let lift = BallsBouncing.lift(of: 1, at: Double(step) * 0.01)
            #expect(lift > -1e-6 && lift < 1 + 1e-6)
        }
    }

    @Test func timeBeforeTheReferenceDateCountsToo() {
        #expect(abs(LoopTime.progress(at: -0.25, period: 1) - 0.75) < 1e-9)
    }
}

import DesignSystem
import Testing

@testable import ATROX

struct ProfileMilestonesTests {
    private let ladder = [1, 5, 10]

    @Test func beforeTheFirstRungAimsAtIt() {
        let m = Milestone.progress(0, ladder: ladder)
        #expect(m.tier == 0)
        #expect(m.reached == 0)
        #expect(m.target == 1)
        #expect(m.fraction == 0)
        #expect(!m.isComplete)
    }

    @Test func betweenRungsFillsTowardTheNextOne() {
        let m = Milestone.progress(7, ladder: ladder)
        #expect(m.tier == 2)
        #expect(m.reached == 5)
        #expect(m.target == 10)
        #expect(abs(m.fraction - 0.7) < 1e-9)
    }

    @Test func landingOnARungAimsAtTheNext() {
        let m = Milestone.progress(5, ladder: ladder)
        #expect(m.tier == 2)
        #expect(m.target == 10)
        #expect(abs(m.fraction - 0.5) < 1e-9)
    }

    @Test func pastTheTopIsCompleteAndFull() {
        let m = Milestone.progress(40, ladder: ladder)
        #expect(m.isComplete)
        #expect(m.tier == 3)
        #expect(m.target == 10)
        #expect(m.fraction == 1)
    }

    @Test func negativeCountsAreZero() {
        #expect(Milestone.progress(-3, ladder: ladder) == Milestone.progress(0, ladder: ladder))
    }

    @Test func laddersAreAscending() {
        for ladder in [Milestone.Ladder.workouts, Milestone.Ladder.streakWeeks, Milestone.Ladder.weighIns] {
            #expect(ladder == ladder.sorted())
            #expect(Set(ladder).count == ladder.count)
        }
    }

    @Test func theBandsOfTheLevelsMeetAndCoverTheScale() {
        let bands = ScoreLevel.allCases.map(LevelProgress.band)
        #expect(bands.first?.lowerBound == 0 && bands.last?.upperBound == 100)
        #expect(zip(bands, bands.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
        for score in [3.0, 25, 50, 77, 99] {
            #expect(LevelProgress.band(ScoreLevel(score: score)).contains(score))
        }
    }

    @Test func levelProgressInsideABand() {
        let p = LevelProgress(score: 50)
        #expect(p.level == .intermediate)
        #expect(p.next == .advanced)
        #expect(abs(p.fraction - 0.5) < 1e-9)
        #expect(p.pointsToNext == 10)
    }

    @Test func levelProgressCountsFromTheShownScore() {
        #expect(LevelProgress(score: 79.2).pointsToNext == 1)
        #expect(LevelProgress(score: 18.4).pointsToNext == 2)
        // 37.6 shows as "38", so the gap reads 2, not 3.
        #expect(LevelProgress(score: 37.6).pointsToNext == 2)
        // 39.6 shows as "40" while still Developing: never "0 points".
        #expect(LevelProgress(score: 39.6).pointsToNext == 1)
    }

    @Test func levelBoundsMatchScoreLevel() {
        for level in ScoreLevel.allCases {
            #expect(ScoreLevel(score: LevelProgress.lowerBound(level)) == level)
        }
    }

    @Test func eliteHasNoNextLevel() {
        let p = LevelProgress(score: 97)
        #expect(p.level == .elite)
        #expect(p.next == nil)
        #expect(p.pointsToNext == nil)
        #expect(abs(p.fraction - 0.4) < 1e-9)
    }

    @Test func invalidScoresClamp() {
        #expect(LevelProgress(score: .nan).level == .beginner)
        #expect(LevelProgress(score: 140).level == .elite)
        #expect(LevelProgress(score: -5).fraction == 0)
    }
}

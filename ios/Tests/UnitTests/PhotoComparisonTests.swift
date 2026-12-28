import DataKit
import Foundation
import Testing

@testable import ATROX

@Suite struct PhotoComparisonTests {
    private let user = UUID()

    private func weighIn(_ day: Int, _ kg: Double) -> MeasurementSnapshot {
        MeasurementSnapshot(userId: user, input: MeasurementInput(date: Date(timeIntervalSince1970: Double(day) * 86_400), weightKg: kg))
    }

    @Test func onlyAPoseTakenTwiceCanBeCompared() {
        let old = weighIn(1, 65), new = weighIn(40, 61)
        let comparison = PhotoComparison(measurements: [new, old], index: [old.id: [.front, .side], new.id: [.front, .back]])
        #expect(comparison.poses == [.front])
        #expect(comparison.isPossible)
        #expect(!PhotoComparison(measurements: [new, old], index: [new.id: [.front, .side, .back]]).isPossible)
        #expect(!PhotoComparison(measurements: [], index: [:]).isPossible)
    }

    @Test func itOpensOnTheFirstAndTheLatestPhoto() throws {
        let all = [weighIn(40, 61), weighIn(20, 62.5), weighIn(1, 65)]
        let comparison = PhotoComparison(measurements: all, index: Dictionary(uniqueKeysWithValues: all.map { ($0.id, [.front]) }))
        let pair = try #require(comparison.opening(.front))
        #expect(pair.before.id == all[2].id)
        #expect(pair.after.id == all[0].id)
        #expect(pair.weightChangeKg == -4)
        #expect(comparison.opening(.side) == nil)
    }

    @Test func theOlderPhotoStaysOnTheLeft() throws {
        let all = [weighIn(1, 65), weighIn(20, 62.5), weighIn(40, 61)]
        let comparison = PhotoComparison(measurements: all, index: Dictionary(uniqueKeysWithValues: all.map { ($0.id, [.front]) }))
        let pair = try #require(comparison.opening(.front))
        #expect(comparison.earlier(than: pair.after, .front).map(\.id) == [all[0].id, all[1].id])
        #expect(comparison.later(than: pair.before, .front).map(\.id) == [all[1].id, all[2].id])
    }

    @Test func anotherPoseKeepsTheTwoDaysWhenItHasThem() throws {
        let all = [weighIn(1, 65), weighIn(20, 62.5), weighIn(40, 61)]
        let index: [UUID: Set<ProgressPose>] = [all[0].id: [.front, .side], all[1].id: [.front, .side, .back], all[2].id: [.front, .side, .back]]
        let comparison = PhotoComparison(measurements: all, index: index)
        var chosen = try #require(comparison.opening(.front))
        chosen.after = try #require(comparison.shots[.front]?[1])
        #expect(comparison.pair(.side, keeping: chosen) == chosen)
        // The back was not photographed on the first day.
        #expect(comparison.pair(.back, keeping: chosen) == comparison.opening(.back))
    }
}

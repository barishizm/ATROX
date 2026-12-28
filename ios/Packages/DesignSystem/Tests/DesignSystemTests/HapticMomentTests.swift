@testable import DesignSystem
import Foundation
import Testing

@MainActor
@Suite struct HapticMomentTests {
    private let all: [HapticMoment] = [
        .setDone, .record, .restCount(3), .restCount(2), .restCount(1), .restOver, .xp, .goal, .rankUp, .countUp, .reveal, .water,
        .removed, .restored,
    ]

    @Test func everyPatternIsPlayable() {
        for moment in all {
            #expect(!moment.beats.isEmpty, "\(moment)")
            for beat in moment.beats {
                #expect((0...1).contains(beat.intensity) && (0...1).contains(beat.sharpness), "\(moment)")
                #expect(beat.time >= 0 && beat.length >= 0, "\(moment)")
            }
            #expect(moment.beats.map(\.time) == moment.beats.map(\.time).sorted(), "\(moment)")
        }
    }

    @Test func noPatternGoesOnForLong() {
        for moment in all {
            let end = moment.beats.map { $0.time + $0.length }.max() ?? 0
            #expect(end <= 1.4, "\(moment)")
        }
    }

    @Test func everyMomentFeelsDifferent() {
        for (index, moment) in all.enumerated() { for other in all.dropFirst(index + 1) { #expect(moment.beats != other.beats, "\(moment) \(other)") } }
    }

    @Test func theLastSecondsGetFirmer() {
        let strength = [3, 2, 1].compactMap { HapticMoment.restCount($0).beats.first?.intensity }
        #expect(strength == strength.sorted() && Set(strength).count == 3)
    }

    @Test func aRecordStartsAfterTheKnockOfItsSet() {
        let knock = HapticMoment.setDone.beats.map { $0.time + $0.length }.max() ?? 0
        #expect((HapticMoment.record.beats.first?.time ?? 0) > knock)
        #expect(HapticMoment.record.fallback == nil, "the tap was already answered")
    }

    @Test func onUntilSwitchedOff() throws {
        let defaults = try #require(UserDefaults(suiteName: "haptics-\(UUID().uuidString)"))
        #expect(Haptics.isEnabled(in: defaults))
        defaults.set(false, forKey: Haptics.enabledKey)
        #expect(!Haptics.isEnabled(in: defaults))
    }
}

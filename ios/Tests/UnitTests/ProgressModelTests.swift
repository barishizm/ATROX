import DataKit
import Foundation
import StrengthKit
import Testing

@testable import ATROX

@Suite struct ProgressModelTests {
    @Test func paceBandsAroundTheExpectedScore() {
        #expect(ProgressModel.pace(value: 75) == .faster)
        #expect(ProgressModel.pace(value: 60) == .faster)
        #expect(ProgressModel.pace(value: 50) == .onTrack)
        #expect(ProgressModel.pace(value: 41) == .onTrack)
        #expect(ProgressModel.pace(value: 40) == .slower)
        #expect(ProgressModel.pace(value: 12) == .slower)
        #expect(ProgressModel.pace(value: nil) == .unknown)
    }

    @Test func percentTextIsSignedAndLocaleAware() {
        #expect(ProgressModel.percentText(0.0234, locale: Locale(identifier: "en")) == "+2.3 %")
        #expect(ProgressModel.percentText(0.0234, locale: Locale(identifier: "tr")) == "+2,3 %")
        #expect(ProgressModel.percentText(-0.01, locale: Locale(identifier: "en")) == "−1 %")
    }

    @Test func chartScaleCentresTheDataOnRoundLines() {
        for (low, high) in [(109.0, 137.0), (84.2, 85.0), (137.4, 137.4), (126.4, 137.4), (40.0, 45.0)] {
            let scale = DGLineChart.valueScale(low: low, high: high)
            #expect(scale.min <= low && scale.max >= high)
            #expect(abs((scale.min + scale.max) / 2 - (low + high) / 2) <= scale.step / 2)
            #expect(scale.max - scale.min >= (high - low) * 1.3 - 1e-9)
        }
        #expect(DGLineChart.valueScale(low: 109, high: 137) == (100, 145, 15))
        #expect(DGLineChart.decimals(100, 15) == 0)
        #expect(DGLineChart.decimals(39, 2.5) == 1)
    }

    @Test func volumeWeeksGrowWithTheRange() {
        let weeks = ChartRange.allCases.map(ProgressModel.volumeWeeks)
        #expect(weeks == weeks.sorted() && weeks.first == 4 && weeks.last == 52)
    }

    @Test func nearestPicksTheClosestPointInTime() {
        struct Item { let date: Date }
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let items = [0, 10, 20].map { Item(date: base.addingTimeInterval(Double($0) * 86_400)) }
        #expect(ProgressModel.nearest(items, to: base.addingTimeInterval(8 * 86_400), at: \.date)?.date == items[1].date)
        #expect(ProgressModel.nearest(items, to: base.addingTimeInterval(-50 * 86_400), at: \.date)?.date == items[0].date)
        #expect(ProgressModel.nearest([Item](), to: base, at: \.date) == nil)
    }
}

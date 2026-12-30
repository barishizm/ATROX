import CoreGraphics
import Testing

@testable import DesignSystem

@Suite struct MiniChartsTests {
    private let size = CGSize(width: 100, height: 40)

    @Test func barsFillTheWidthAndTheTallestReachesTheTop() throws {
        let bars = MiniBars.bars([5, 10, 0], in: size)
        #expect(bars.count == 3)
        #expect(bars.first?.minX == 0)
        let last = try #require(bars.last)
        #expect(abs(last.maxX - 100) < 0.001)
        #expect(bars[1].minY == 0 && bars[1].maxY == 40)
        #expect(bars[0].height == 20)
        #expect(last.height == 2, "a day without anything keeps its place")
    }

    @Test func aWeekWithoutAnythingIsALineOnTheGround() {
        #expect(MiniBars.bars([0, 0], in: size).allSatisfy { $0.height == 2 && $0.maxY == 40 })
        #expect(MiniBars.bars([], in: size).isEmpty)
    }

    @Test func aSmallValueIsNotTakenForNone() {
        #expect(MiniBars.bars([1, 1000], in: size)[0].height == 4)
    }

    @Test func aLineKeepsTheDistancesInTime() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 50)
        let places = MiniLine.places([.init(x: 0, y: 60), .init(x: 1, y: 70), .init(x: 4, y: 80)], in: area)
        #expect(places.map(\.x) == [0, 25, 100])
        #expect(places.map(\.y) == [50, 25, 0])
    }

    @Test func aValueThatNeverMovedIsDrawnThroughTheMiddle() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 50)
        #expect(MiniLine.places([.init(x: 0, y: 80), .init(x: 2, y: 80)], in: area).map(\.y) == [25, 25])
        #expect(MiniLine.places([.init(x: 3, y: 80)], in: area) == [CGPoint(x: 50, y: 25)])
        #expect(MiniLine.places([], in: area).isEmpty)
    }

    @Test func aSmallChangeStaysSmall() {
        let area = CGRect(x: 0, y: 0, width: 100, height: 40), points: [MiniLine.Point] = [.init(x: 0, y: 80), .init(x: 1, y: 81)]
        #expect(MiniLine.places(points, in: area, span: 4).map(\.y) == [25, 15], "around the middle")
        #expect(MiniLine.places(points, in: area, span: 0.5).map(\.y) == [40, 0], "a larger change uses the whole height")
    }

    @Test func partsShareTheWidthAndLeaveOutWhatIsNotThere() throws {
        let pieces = MiniShares.pieces([1, 0, 3], in: CGSize(width: 102, height: 12))
        #expect(pieces.count == 3 && pieces[1] == nil)
        let first = try #require(pieces[0]), last = try #require(pieces[2])
        #expect(first.minX == 0 && first.width == 25)
        #expect(last.minX == 27 && last.width == 75, "one gap, between the two that are there")
        #expect(MiniShares.pieces([0, 0], in: size).allSatisfy { $0 == nil })
    }

    @Test func aValueOutsideTheScaleStaysAtItsEnd() {
        #expect(MiniRange.share(of: 25, in: 15...35) == 0.5)
        #expect(MiniRange.share(of: 10, in: 15...35) == 0)
        #expect(MiniRange.share(of: 50, in: 15...35) == 1)
    }

    @Test func comparedBarsShareOneScale() {
        #expect(MiniCompare.shares([49.5, 99], whole: nil) == [0.5, 1])
        #expect(MiniCompare.shares([0.85, 0.15], whole: 1) == [0.85, 0.15], "parts of a whole do not fill the row")
        #expect(MiniCompare.shares([-0.4, 1.3], whole: nil) == [0, 1], "less than nothing has no length")
        #expect(MiniCompare.shares([0, 0], whole: nil) == [0, 0])
    }
}

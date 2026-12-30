import CoreGraphics
import Testing

@testable import ATROX

/// The wave is laid out once and slides by one wavelength, over and over.
struct WaterWavesTests {
    private let rect = CGRect(x: 0, y: 0, width: 330, height: 380)
    private var wavelength: CGFloat { rect.width / WaterSurface.waves }

    private func points(_ level: CGFloat, edgeOnly: Bool = true) -> [CGPoint] {
        var points: [CGPoint] = []
        WaterSurface(level: level, edgeOnly: edgeOnly).path(in: rect).applyWithBlock { element in
            if element.pointee.type != .closeSubpath { points.append(element.pointee.points[0]) }
        }
        return points
    }

    /// However far it has slid, no gap opens at either side.
    @Test(arguments: [0.04, 0.5, 1])
    func theWaterReachesBothEdges(level: Double) {
        let bounds = WaterSurface(level: level).path(in: rect).boundingBoxOfPath
        #expect(abs(bounds.minX + wavelength) < 0.01)
        #expect(abs(bounds.maxX - rect.maxX) < 0.01)
        #expect(abs(bounds.maxY - rect.maxY) < 0.01)
    }

    /// The end of the slide looks like its start: a wavelength further on the surface is just as high.
    @Test(arguments: [0.0, 40, 110, 165, 219])
    func theSlideHasNoSeam(distance: Double) throws {
        let start = try height(at: -wavelength + distance), end = try height(at: distance)
        #expect(abs(start - end) < 0.05)
    }

    private func height(at x: CGFloat) throws -> CGFloat {
        let line = points(0.5)
        let index = try #require(line.lastIndex { $0.x <= x + 0.001 })
        let left = line[index], right = line[min(index + 1, line.count - 1)]
        return right.x > left.x ? left.y + (right.y - left.y) * (x - left.x) / (right.x - left.x) : left.y
    }

    /// Paths blend into each other only with the same number of points.
    @Test func everyLevelHasTheSamePoints() {
        #expect(points(0.04, edgeOnly: false).count == points(1, edgeOnly: false).count)
    }
}

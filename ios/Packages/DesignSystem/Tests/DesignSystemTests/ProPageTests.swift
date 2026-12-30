import CoreGraphics
@testable import DesignSystem
import Testing

/// The lamps and the lit figure on the page of ATROX Pro.
@Suite struct ProPageTests {
    @Test func theLampsGoFromBlueToGoldAndBack() {
        #expect(ProLight.rgb(at: 0) == ProLight.hues.first)
        #expect(ProLight.rgb(at: 0.5) == ProLight.hues.last)
        #expect(ProLight.rgb(at: 0.125) == ProLight.rgb(at: 0.875))
        #expect(ProLight.rgb(at: 3) == ProLight.rgb(at: 0))
        #expect(ProLight.rgb(at: -0.5) == ProLight.rgb(at: 0.5))
    }

    /// Fourteen seconds at thirty pictures a second: no step between two of them may be seen, not even where a turn ends.
    @Test func theirColourNeverJumps() {
        let steps = 420
        for step in 0..<steps {
            let one = ProLight.rgb(at: Double(step) / Double(steps)), next = ProLight.rgb(at: Double(step + 1) / Double(steps))
            #expect(max(abs(one.r - next.r), abs(one.g - next.g), abs(one.b - next.b)) < 0.03, "step \(step)")
        }
    }

    @MainActor @Test func theBandBeginsBelowTheFeetAndEndsAboveTheHead() {
        let reach = LitFigure.band / 2 + LitFigure.lean
        #expect(LitFigure.middle(at: 0) - reach >= 1 - 1e-9)
        #expect(LitFigure.middle(at: 1) + reach <= 1e-9)
        #expect(LitFigure.middle(at: 0.5) < LitFigure.middle(at: 0.4))
        // Between two bands it waits out of the picture.
        #expect(LitFigure.middle(at: 1.4) == LitFigure.middle(at: 1))
    }

    /// One mask stands for all seventeen: it covers what each of them covers, and not the head.
    @Test func theJoinedMaskHoldsEveryMuscle() throws {
        let masks = try Muscle.allCases.map { try #require(AnatomyFigureArt.image("anatomy_front_\($0.rawValue)"), "\($0)") }
        let hit = try #require(AnatomyFigureArt.image("anatomy_front_hit").flatMap(AnatomyFigureArt.hitMap))
        let joined = try #require(AnatomyFigureArt.join(masks))
        #expect(joined.width == hit.width && joined.height == hit.height)
        let alpha = try #require(Self.alpha(of: joined))
        var covered = 0, muscle = 0
        for index in hit.values.indices where hit.values[index] > 0 {
            muscle += 1
            if alpha[index] > 100 { covered += 1 }
        }
        #expect(Double(covered) > Double(muscle) * 0.9)
        #expect(alpha[80 * joined.width + 327] == 0)
        #expect(AnatomyFigureArt.join([]) == nil)
    }

    private static func alpha(of image: CGImage) -> [UInt8]? {
        var values = [UInt8](repeating: 0, count: image.width * image.height)
        let isDrawn = values.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return isDrawn ? values : nil
    }
}

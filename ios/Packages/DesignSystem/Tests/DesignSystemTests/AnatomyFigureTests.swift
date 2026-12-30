import CoreGraphics
@testable import DesignSystem
import Foundation
import Testing

@Suite struct AnatomyFigureTests {
    /// The hit maps store `Muscle.allCases` indices; the asset script writes them in raw-value order.
    @Test func muscleOrderMatchesTheHitMapEncoding() {
        let raw = Muscle.allCases.map(\.rawValue)
        #expect(raw == raw.sorted())
        #expect(AnatomyHitMap.muscle(index: 0) == nil)
        #expect(AnatomyHitMap.muscle(index: 1) == .abdominals)
        #expect(AnatomyHitMap.muscle(index: 6) == .chest)
        #expect(AnatomyHitMap.muscle(index: 17) == .triceps)
        #expect(AnatomyHitMap.muscle(index: 18) == nil)
    }

    @Test func hitLookupScalesTheTapIntoThePicture() {
        // 2 x 2 map: only the top-right pixel is chest
        let map = AnatomyHitMap(width: 2, height: 2, values: [0, 6, 0, 0])
        let size = CGSize(width: 100, height: 200)
        #expect(map.muscle(at: CGPoint(x: 75, y: 50), in: size) == .chest)
        #expect(map.muscle(at: CGPoint(x: 25, y: 50), in: size) == nil)
        #expect(map.muscle(at: CGPoint(x: 150, y: 50), in: size) == nil)
        #expect(map.muscle(at: CGPoint(x: -1, y: 50), in: size) == nil)
        #expect(map.muscle(at: .zero, in: .zero) == nil)
        #expect(map.bounds[.chest] == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
    }

    @Test func picturesShipForBothSidesWithMatchingSizes() throws {
        for face in AnatomyFigureFace.allCases {
            let base = try #require(AnatomyFigureArt.image("anatomy_\(face.rawValue)_base"))
            let hit = try #require(AnatomyFigureArt.image("anatomy_\(face.rawValue)_hit").flatMap(AnatomyFigureArt.hitMap))
            #expect(hit.width == base.width && hit.height == base.height)
            for muscle in Muscle.allCases {
                let mask = try #require(AnatomyFigureArt.image("anatomy_\(face.rawValue)_\(muscle.rawValue)"), "\(face) \(muscle)")
                #expect(mask.width == base.width && mask.height == base.height)
            }
            #expect(hit.values.allSatisfy { Int($0) <= Muscle.allCases.count })
        }
    }

    /// The square a muscle is shown in must hold it: a cut beside it would be a picture of nothing.
    @Test func theSmallPictureOfAMuscleShowsTheMuscle() throws {
        for muscle in Muscle.allCases {
            let cut = MuscleCut(muscle)
            #expect(CGRect(origin: .zero, size: MuscleCut.canvas).contains(cut.frame), "\(muscle) leaves the picture")
            let hit = try #require(AnatomyFigureArt.image("anatomy_\(cut.face.rawValue)_hit").flatMap(AnatomyFigureArt.hitMap))
            var inside = 0
            for y in Int(cut.frame.minY)..<Int(cut.frame.maxY) {
                for x in Int(cut.frame.minX)..<Int(cut.frame.maxX) where AnatomyHitMap.muscle(index: Int(hit.values[y * hit.width + x])) == muscle {
                    inside += 1
                }
            }
            #expect(inside > 800, "\(muscle): \(inside) of its pixels are in the square")
        }
    }

    @MainActor @Test func theSmallPictureTakesTheColourOfTheLevel() throws {
        let plain = try #require(AnatomyFigureArt.shared.picture(of: .chest, level: nil, scheme: .dark))
        let elite = try #require(AnatomyFigureArt.shared.picture(of: .chest, level: .elite, scheme: .dark))
        #expect(plain.width == MuscleCut.pixels && plain.height == MuscleCut.pixels)
        #expect(plain.dataProvider?.data != elite.dataProvider?.data)
        #expect(AnatomyFigureArt.shared.picture(of: .chest, level: .elite, scheme: .dark) === elite, "coloured once")
    }

    @Test func everyMuscleCanBeTappedOnAtLeastOneSide() throws {
        var shown = Set<Muscle>()
        for face in AnatomyFigureFace.allCases {
            let hit = try #require(AnatomyFigureArt.image("anatomy_\(face.rawValue)_hit").flatMap(AnatomyFigureArt.hitMap))
            shown.formUnion(hit.bounds.keys)
        }
        #expect(shown == Set(Muscle.allCases))
    }

    /// From the front only a sliver of the glutes shows, between the legs; coloured, it reads as a mistake.
    @Test func theGlutesAreShownFromBehindOnly() throws {
        let front = try #require(AnatomyFigureArt.image("anatomy_front_hit").flatMap(AnatomyFigureArt.hitMap))
        let back = try #require(AnatomyFigureArt.image("anatomy_back_hit").flatMap(AnatomyFigureArt.hitMap))
        #expect(front.bounds[.glutes] == nil && back.bounds[.glutes] != nil)
    }

    /// A few pixels of the back show beside the neck from the front: a touch there picked "Middle back".
    @Test func aMuscleBehindTheBodyCannotBeTouchedThroughAGap() throws {
        let front = try #require(AnatomyFigureArt.image("anatomy_front_hit").flatMap(AnatomyFigureArt.hitMap))
        let back = try #require(AnatomyFigureArt.image("anatomy_back_hit").flatMap(AnatomyFigureArt.hitMap))
        #expect(front.bounds[.middleBack] == nil && front.bounds[.lowerBack] == nil && back.bounds[.chest] == nil)
        #expect(back.bounds[.middleBack] != nil && back.bounds[.lowerBack] != nil && front.bounds[.chest] != nil)
    }
}

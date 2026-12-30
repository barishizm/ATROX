import CoreGraphics
import SwiftUI

/// The body from the front in its own grey, with a band of white light climbing over its muscles, for the page of ATROX Pro.
/// One band behind one mask, so a frame costs the same however many muscles the light crosses.
public struct LitFigure: View {
    /// Width divided by height.
    public static let aspect = MuscleCut.canvas.width / MuscleCut.canvas.height
    /// The height of the band as a share of the body, and how far it leans across it.
    static let band = 0.5
    static let lean = 0.3

    private let climb: Double
    @State private var muscles: CGImage?

    /// - Parameter climb: where the band is, from 0 (still below the feet) to 1 (past the head).
    public init(climb: Double) { self.climb = climb }

    public var body: some View {
        ZStack {
            if let art = AnatomyFigureArt.shared.art(for: .front) {
                picture(art.base)
                // The picture's own shade once more: at rest the body stands half in the dark.
                picture(art.base).blendMode(.multiply).opacity(0.45)
                if let muscles {
                    let light = light
                    Group {
                        // Head, hands and tendons catch some of it, the muscles all of it.
                        light.mask { picture(art.base) }.blendMode(.overlay).opacity(0.35)
                        light.mask { picture(muscles) }.blendMode(.overlay).opacity(0.5)
                        light.mask { picture(muscles) }.blendMode(.softLight).opacity(0.8)
                    }
                    .transition(.opacity)
                }
            }
        }
        .compositingGroup()
        .aspectRatio(Self.aspect, contentMode: .fit)
        .accessibilityHidden(true)
        .task {
            let found = await AnatomyFigureArt.shared.muscles()
            withMotion(DSMotion.draw) { muscles = found }
        }
    }

    private var light: LinearGradient {
        let middle = Self.middle(at: climb), half = Self.band / 2
        return LinearGradient(
            stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: 0.5), .init(color: .white.opacity(0), location: 1)],
            startPoint: UnitPoint(x: 0.5 - Self.lean, y: middle + half), endPoint: UnitPoint(x: 0.5 + Self.lean, y: middle - half)
        )
    }

    /// The middle of the band as a share of the picture's height from the top. It leaves the picture on both ends, lean included.
    static func middle(at climb: Double) -> Double {
        let reach = band / 2 + lean
        return 1 + reach - min(max(climb, 0), 1) * (1 + 2 * reach)
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
    }
}

extension AnatomyFigureArt {
    /// All muscles of the front in one picture whose alpha is their coverage. Drawn once, off the main thread.
    func muscles() async -> CGImage? {
        if let frontMuscles { return frontMuscles }
        guard let side = art(for: .front) else { return nil }
        let image = await Self.joinInBackground(Array(side.masks.values))
        frontMuscles = image
        return image
    }

    @concurrent private nonisolated static func joinInBackground(_ masks: [CGImage]) async -> CGImage? { join(masks) }

    nonisolated static func join(_ masks: [CGImage]) -> CGImage? {
        guard let first = masks.first else { return nil }
        let area = CGRect(x: 0, y: 0, width: first.width, height: first.height)
        guard let grey = CGContext(
            data: nil, width: first.width, height: first.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        grey.setBlendMode(.lighten)
        for mask in masks { grey.draw(mask, in: area) }
        guard let coverage = grey.makeImage(), let space = CGColorSpace(name: CGColorSpace.sRGB), let result = CGContext(
            data: nil, width: first.width, height: first.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        result.clip(to: area, mask: coverage)
        result.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        result.fill(area)
        return result.makeImage()
    }
}

#Preview("Light") {
    HStack {
        LitFigure(climb: 0)
        LitFigure(climb: 0.45)
        LitFigure(climb: 0.65)
    }
    .dsPreview(.dark)
}

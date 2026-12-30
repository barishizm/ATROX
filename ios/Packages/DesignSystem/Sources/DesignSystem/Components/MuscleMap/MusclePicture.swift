import CoreGraphics
import SwiftUI

/// A muscle's picture for a list or a card: a square of the anatomy figure around it. The muscle stands in the colour of its level,
/// or lit where it has none, and the body around it stays grey.
public struct MusclePicture: View {
    private let muscle: Muscle
    private let level: ScoreLevel?
    private let size: CGFloat
    private let radius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public init(_ muscle: Muscle, level: ScoreLevel? = nil, size: CGFloat = 44, radius: CGFloat = Radius.sm) {
        self.muscle = muscle
        self.level = level
        self.size = size
        self.radius = radius
    }

    public var body: some View {
        ZStack {
            DSColor.surfaceOverlay
            if let image = AnatomyFigureArt.shared.picture(of: muscle, level: level, scheme: colorScheme) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The square of the figure a muscle is shown in: the side it is best seen on, the middle and the width in points of the rendered
/// picture (658 × 1200). Arms and shoulders come from one side of the body, or they would be two specks.
struct MuscleCut: Sendable, Equatable {
    static let canvas = CGSize(width: 658, height: 1200)

    let face: AnatomyFigureFace
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat

    var frame: CGRect { CGRect(x: x - width / 2, y: y - width / 2, width: width, height: width) }

    init(_ face: AnatomyFigureFace, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
        self.face = face
        self.x = x
        self.y = y
        self.width = width
    }

    init(_ muscle: Muscle) {
        self = switch muscle {
        case .abdominals: Self(.front, 318, 425, 330)
        case .abductors: Self(.back, 312, 520, 250)
        case .adductors: Self(.front, 316, 700, 300)
        case .biceps: Self(.front, 470, 345, 215)
        case .calves: Self(.back, 308, 965, 320)
        case .chest: Self(.front, 318, 283, 290)
        case .forearms: Self(.front, 528, 455, 250)
        case .glutes: Self(.back, 312, 590, 290)
        case .hamstrings: Self(.back, 312, 760, 320)
        case .lats: Self(.back, 312, 385, 310)
        case .lowerBack: Self(.back, 312, 525, 190)
        case .middleBack: Self(.back, 310, 300, 250)
        case .neck: Self(.front, 322, 165, 190)
        case .quadriceps: Self(.front, 318, 715, 350)
        case .shoulders: Self(.front, 447, 275, 215)
        case .traps: Self(.back, 312, 235, 300)
        case .triceps: Self(.back, 458, 355, 235)
        }
    }

    /// The square out of the picture and out of the muscle's mask, small enough to stand in a list.
    func pieces(base: CGImage, mask: CGImage) -> AnatomyFigureArt.Piece? {
        guard let base = Self.draw(base, frame, in: CGColorSpace(name: CGColorSpace.sRGB), CGImageAlphaInfo.premultipliedLast),
              let mask = Self.draw(mask, frame, in: CGColorSpaceCreateDeviceGray(), CGImageAlphaInfo.none) else { return nil }
        return AnatomyFigureArt.Piece(base: base, mask: mask)
    }

    /// Three pixels for each point of the largest place it is shown in.
    static let pixels = 180

    private static func draw(_ image: CGImage, _ frame: CGRect, in space: CGColorSpace?, _ alpha: CGImageAlphaInfo) -> CGImage? {
        guard let space, let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        // Core Graphics counts from the bottom.
        let scale = CGFloat(pixels) / frame.width
        context.draw(image, in: CGRect(
            x: -frame.minX * scale, y: -(canvas.height - frame.maxY) * scale, width: canvas.width * scale, height: canvas.height * scale
        ))
        return context.makeImage()
    }
}

extension AnatomyFigureArt {
    struct Piece: Sendable {
        let base: CGImage
        let mask: CGImage
    }

    struct PictureKey: Hashable {
        let muscle: Muscle
        let level: ScoreLevel?
        let scheme: ColorScheme
    }

    /// Coloured once and kept: a list of all seventeen scrolls like a list of photographs.
    func picture(of muscle: Muscle, level: ScoreLevel?, scheme: ColorScheme) -> CGImage? {
        let key = PictureKey(muscle: muscle, level: level, scheme: scheme)
        if let picture = pictures[key] { return picture }
        guard let piece = piece(of: muscle) else { return nil }
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let tint = (level.map(DSColor.levelFill) ?? DSColor.accent).resolve(in: environment).cgColor
        let picture = Self.color(piece, with: tint, isLit: level == nil)
        pictures[key] = picture
        return picture
    }

    private func piece(of muscle: Muscle) -> Piece? {
        if let piece = pieces[muscle] { return piece }
        let cut = MuscleCut(muscle)
        guard let side = art(for: cut.face), let mask = side.masks[muscle] else { return nil }
        let piece = cut.pieces(base: side.base, mask: mask)
        pieces[muscle] = piece
        return piece
    }

    /// The same colouring as on the large figure: the level's hue over the picture's own light and shade; without a level the muscle
    /// is lit, since white has no hue to lend.
    static func color(_ piece: Piece, with tint: CGColor, isLit: Bool) -> CGImage? {
        let area = CGRect(x: 0, y: 0, width: piece.base.width, height: piece.base.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: piece.base.width, height: piece.base.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(piece.base, in: area)
        context.clip(to: area, mask: piece.mask)
        let layers: [(CGBlendMode, CGFloat)] = isLit ? [(.normal, 0.58), (.softLight, 0.5)] : [(.color, 1), (.softLight, 0.45)]
        for (mode, alpha) in layers {
            context.setBlendMode(mode)
            context.setFillColor(tint.copy(alpha: alpha) ?? tint)
            context.fill(area)
        }
        return context.makeImage()
    }
}

#Preview("Muscles") {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(60)), count: 5), spacing: Spacing.sm) {
        ForEach(Muscle.allCases, id: \.self) { MusclePicture($0, size: 56) }
        ForEach(ScoreLevel.allCases, id: \.self) { MusclePicture(.lats, level: $0, size: 56) }
    }
    .dsPreview(.dark)
}

import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// Rendered anatomical figure: the front and back of a male body, turned slightly off-axis, with each of the 17
/// catalog muscles tinted either by its 0…1 intensity on the same ramp as `MuscleMapView`, or by the colour of its
/// score level (`DSColor.level`); a muscle with neither keeps the neutral grey. Tapping reports the muscle under
/// the finger; with a `selected` muscle everything else steps back. Each muscle is a VoiceOver element placed over
/// its area. The pictures are pre-rendered from BodyParts3D (© The Database Center for Life Science, CC BY 4.0;
/// see the app's acknowledgements): a neutral base per side, one coverage mask per muscle and a hit map.
public struct AnatomyFigureView: View {
    private let intensities: [Muscle: Double]
    private let levels: [Muscle: ScoreLevel]?
    private let selected: Muscle?
    /// The figure answers a question: a muscle is picked or it is not, there is no share to read out.
    private let picks: Set<Muscle>?
    private let onSelect: ((Muscle) -> Void)?

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(intensities: [Muscle: Double], selected: Muscle? = nil, onSelect: ((Muscle) -> Void)? = nil) {
        self.intensities = intensities
        levels = nil
        picks = nil
        self.selected = selected
        self.onSelect = onSelect
    }

    /// Each scored muscle in the colour of its level; unscored muscles stay grey.
    public init(levels: [Muscle: ScoreLevel], selected: Muscle? = nil, onSelect: ((Muscle) -> Void)? = nil) {
        intensities = [:]
        self.levels = levels
        picks = nil
        self.selected = selected
        self.onSelect = onSelect
    }

    /// Any number of muscles to pick by touching them.
    public init(picked: Set<Muscle>, onSelect: @escaping (Muscle) -> Void) {
        intensities = Dictionary(uniqueKeysWithValues: picked.map { ($0, 1) })
        levels = nil
        picks = picked
        selected = nil
        self.onSelect = onSelect
    }

    /// Reads the pictures in the background, so the first page with a figure does not hold up the screen for them.
    public static func warmUp() async { await AnatomyFigureArt.shared.warmUp() }

    public var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            side(.front)
            side(.back)
        }
    }

    @ViewBuilder
    private func side(_ face: AnatomyFigureFace) -> some View {
        if let art = AnatomyFigureArt.shared.art(for: face) {
            GeometryReader { proxy in
                ZStack {
                    figure(art)
                    accessibilityLayer(art, size: proxy.size)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    guard let onSelect, let muscle = art.hit.muscle(at: location, in: proxy.size) else { return }
                    onSelect(muscle)
                }
            }
            .aspectRatio(art.aspectRatio, contentMode: .fit)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(face == .front ? Self.frontLabel(locale) : Self.backLabel(locale)))
        } else {
            Color.clear.aspectRatio(0.55, contentMode: .fit).accessibilityHidden(true)
        }
    }

    /// Base picture, one tint per muscle, and the step back for everything but the picked muscle.
    private func figure(_ art: AnatomyFigureArt.Side) -> some View {
        let highlight = DSColor.accent
        return ZStack {
            picture(art.base)
            ForEach(Muscle.allCases, id: \.self) { muscle in
                if let mask = art.masks[muscle] {
                    tint(muscle, mask: mask, highlight: highlight)
                        .opacity(MuscleMapView.emphasis(of: [muscle], selected: selected))
                }
            }
            if let selected, let mask = art.masks[selected] {
                (colorScheme == .dark ? Color.black.opacity(0.45) : Color.white.opacity(0.5)).mask { picture(art.base) }
                picture(art.base).mask { picture(mask).luminanceToAlpha() }
                tint(selected, mask: mask, highlight: highlight)
            }
        }
        .compositingGroup()
        .animation(reduceMotion ? nil : DSMotion.state, value: intensities)
        .animation(reduceMotion ? nil : DSMotion.state, value: levels)
        .animation(reduceMotion ? nil : DSMotion.state, value: selected)
        .accessibilityHidden(true)
    }

    /// The muscle's colour laid over the picture's own light and shade (colour blend keeps the shading).
    @ViewBuilder
    private func tint(_ muscle: Muscle, mask: CGImage, highlight: Color) -> some View {
        let level = MuscleIntensities.clamped(intensities[muscle])
        if let levels {
            if let scoreLevel = levels[muscle] {
                let color = DSColor.levelFill(scoreLevel)
                Rectangle().fill(color).mask { picture(mask).luminanceToAlpha() }.blendMode(.color)
                Rectangle().fill(color.opacity(0.45)).mask { picture(mask).luminanceToAlpha() }.blendMode(.softLight)
            }
        } else if level > 0 {
            // White has no hue to lend, so a colour blend would leave the muscle as grey as the rest: it is lit instead
            // (inked on the light ground). Thin enough that the shading of the picture still shows.
            Rectangle()
                .fill(highlight.opacity(0.02 + 0.56 * level))
                .mask { picture(mask).luminanceToAlpha() }
            Rectangle()
                .fill(highlight.opacity(0.15 + 0.35 * level))
                .mask { picture(mask).luminanceToAlpha() }
                .blendMode(.softLight)
        }
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
    }

    /// One VoiceOver element per muscle, over its area of the picture.
    private func accessibilityLayer(_ art: AnatomyFigureArt.Side, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Muscle.allCases, id: \.self) { muscle in
                if let box = art.hit.bounds[muscle] {
                    Color.clear
                        .frame(width: box.width * size.width, height: box.height * size.height)
                        .offset(x: box.minX * size.width, y: box.minY * size.height)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(muscle.localizedName(locale: locale)))
                        .accessibilityValue(Text(accessibilityValue(muscle)))
                        .accessibilityAddTraits(onSelect == nil ? [] : .isButton)
                        .accessibilityAddTraits(selected == muscle || picks?.contains(muscle) == true ? .isSelected : [])
                        .accessibilityAction { onSelect?(muscle) }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func accessibilityValue(_ muscle: Muscle) -> String {
        guard picks == nil else { return "" }
        guard let levels else { return MuscleMapView.accessibilityValue(for: [muscle], intensities: intensities, locale: locale) }
        return levels[muscle].map { $0.localizedName(locale: locale) } ?? ""
    }

    private static func frontLabel(_ locale: Locale) -> String { Muscle.localized("musclemap.front", locale: locale) ?? "Front" }
    private static func backLabel(_ locale: Locale) -> String { Muscle.localized("musclemap.back", locale: locale) ?? "Back" }
}

public enum AnatomyFigureFace: String, CaseIterable, Sendable {
    case front, back
}

/// Which muscle lies under each pixel of a side: values are the 1-based index into `Muscle.allCases`, 0 for none.
struct AnatomyHitMap: Sendable {
    let width: Int
    let height: Int
    let values: [UInt8]
    /// Each muscle's area as a fraction of the picture (for placing its accessibility element).
    let bounds: [Muscle: CGRect]

    init(width: Int, height: Int, values: [UInt8]) {
        self.width = width
        self.height = height
        self.values = values
        var box: [Int: (Int, Int, Int, Int)] = [:]
        for y in 0..<height {
            for x in 0..<width {
                let v = Int(values[y * width + x])
                guard v > 0 else { continue }
                let b = box[v] ?? (x, y, x, y)
                box[v] = (min(b.0, x), min(b.1, y), max(b.2, x), max(b.3, y))
            }
        }
        var result: [Muscle: CGRect] = [:]
        for (v, b) in box {
            guard let muscle = Self.muscle(index: v) else { continue }
            result[muscle] = CGRect(x: Double(b.0) / Double(width), y: Double(b.1) / Double(height),
                                    width: Double(b.2 - b.0 + 1) / Double(width), height: Double(b.3 - b.1 + 1) / Double(height))
        }
        bounds = result
    }

    static func muscle(index: Int) -> Muscle? {
        let all = Muscle.allCases
        return index >= 1 && index <= all.count ? all[all.index(all.startIndex, offsetBy: index - 1)] : nil
    }

    /// The muscle at a point of a view of `size` showing the whole picture; nil off the body or outside the view.
    func muscle(at point: CGPoint, in size: CGSize) -> Muscle? {
        guard size.width > 0, size.height > 0 else { return nil }
        let x = Int(point.x / size.width * Double(width)), y = Int(point.y / size.height * Double(height))
        guard x >= 0, y >= 0, x < width, y < height else { return nil }
        return Self.muscle(index: Int(values[y * width + x]))
    }
}

/// Loads the pre-rendered pictures once from the package bundle.
@MainActor
final class AnatomyFigureArt {
    static let shared = AnatomyFigureArt()

    struct Side: Sendable {
        let base: CGImage
        let masks: [Muscle: CGImage]
        let hit: AnatomyHitMap
        var aspectRatio: CGFloat { CGFloat(base.width) / CGFloat(base.height) }
    }

    private var cache: [AnatomyFigureFace: Side] = [:]
    /// The small pictures of single muscles (`MusclePicture`).
    var pieces: [Muscle: Piece] = [:]
    var pictures: [PictureKey: CGImage] = [:]
    /// Every muscle of the front as one mask (`LitFigure`).
    var frontMuscles: CGImage?

    func art(for face: AnatomyFigureFace) -> Side? {
        if let side = cache[face] { return side }
        let side = Self.load(face)
        cache[face] = side
        return side
    }

    func warmUp() async {
        for face in AnatomyFigureFace.allCases where cache[face] == nil {
            let side = await Self.loadInBackground(face)
            cache[face] = cache[face] ?? side
        }
        let sides = cache, missing = Muscle.allCases.filter { pieces[$0] == nil }
        pieces.merge(await Self.cutInBackground(missing, from: sides)) { old, _ in old }
    }

    @concurrent private nonisolated static func cutInBackground(_ muscles: [Muscle], from sides: [AnatomyFigureFace: Side]) async -> [Muscle: Piece] {
        var result: [Muscle: Piece] = [:]
        for muscle in muscles {
            let cut = MuscleCut(muscle)
            if let side = sides[cut.face], let mask = side.masks[muscle] { result[muscle] = cut.pieces(base: side.base, mask: mask) }
        }
        return result
    }

    @concurrent private nonisolated static func loadInBackground(_ face: AnatomyFigureFace) async -> Side? { load(face) }

    private nonisolated static func load(_ face: AnatomyFigureFace) -> Side? {
        guard let base = Self.image("anatomy_\(face.rawValue)_base"),
              let hitImage = Self.image("anatomy_\(face.rawValue)_hit"),
              let hit = Self.hitMap(hitImage) else { return nil }
        var masks: [Muscle: CGImage] = [:]
        for muscle in Muscle.allCases {
            masks[muscle] = Self.image("anatomy_\(face.rawValue)_\(muscle.rawValue)")
        }
        return Side(base: base, masks: masks, hit: hit)
    }

    nonisolated static func image(_ name: String) -> CGImage? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "AnatomyFigure"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Reads the raw 8-bit values of the hit map without any colour conversion.
    nonisolated static func hitMap(_ image: CGImage) -> AnatomyHitMap? {
        guard image.bitsPerComponent == 8, let data = image.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else { return nil }
        let bpp = image.bitsPerPixel / 8, row = image.bytesPerRow
        var channel = 0
        if bpp > 1 {
            let alphaFirst = [.premultipliedFirst, .first, .noneSkipFirst].contains(image.alphaInfo)
            let little = image.bitmapInfo.contains(.byteOrder32Little)
            channel = alphaFirst != little ? 1 : 0
        }
        var values = [UInt8](repeating: 0, count: image.width * image.height)
        for y in 0..<image.height {
            for x in 0..<image.width { values[y * image.width + x] = bytes[y * row + x * bpp + channel] }
        }
        return AnatomyHitMap(width: image.width, height: image.height, values: values)
    }
}

#Preview("Figure") {
    AnatomyFigureView(intensities: [.chest: 0.9, .shoulders: 0.7, .lats: 0.8, .quadriceps: 0.5, .calves: 0.2], selected: nil)
        .frame(height: 320)
        .padding()
        .background(DSColor.background)
}

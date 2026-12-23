import DesignSystem
import SwiftUI

/// A mascot picture cut into layers (tools/mascot/build_rig.py). Frames are fractions of the whole picture.
struct MascotRig {
    enum Part { case eyeL, eyeR, browL, browR, mouth, accent, prop, arm, flame }

    struct Sprite {
        let image: String
        let frame: CGRect
    }

    let body: String
    /// Width divided by height.
    let aspect: CGFloat
    let parts: [Part: Sprite]
}

/// Draws a pose and keeps it alive: it blinks, looks around, winks, and does what the pose is about — a rep with the
/// dumbbell, a bite of salad, a snore. Everything follows from the clock, so nothing has to be started or stopped.
struct LivingMascot: View {
    let pose: MascotPose
    /// Two mascots on one page do not blink together.
    @State private var seed = Double.random(in: 0..<100)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTabSelected) private var isTabSelected
    @State private var isOnScreen = true

    var body: some View {
        if let rig = MascotRig.all[pose], !reduceMotion, IdleMotion.isAllowed {
            // Still while nobody sees it: in a tab kept alive behind another one, or scrolled out of the page.
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isTabSelected || !isOnScreen)) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) + seed
                    MascotPainter(rig: rig, pose: pose, time: time, size: size).draw(in: context)
                }
            }
            .aspectRatio(rig.aspect, contentMode: .fit)
            .onGeometryChange(for: Bool.self, of: { proxy in
                proxy.bounds(of: .scrollView).map { $0.intersects(CGRect(origin: .zero, size: proxy.size)) } ?? true
            }, action: { isOnScreen = $0 })
        } else {
            Image(pose.assetName).resizable().scaledToFit()
        }
    }
}

/// The moves over time, as plain functions of the clock.
enum MascotClock {
    /// A steady pseudo-random number in 0..<1 for each whole `index`.
    static func noise(_ index: Double, _ salt: Double = 0) -> Double {
        let value = sin(index * 127.1 + salt * 311.7) * 43_758.5453
        return value - value.rounded(.down)
    }

    static func smooth(_ value: Double) -> Double {
        let clamped = min(max(value, 0), 1)
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// 1 for the length of a blink's closed moment, 0 otherwise, with soft lids. About every three seconds, now and
    /// then two in a row.
    static func blink(_ time: Double, every period: Double = 3.1) -> Double {
        let cell = (time / period).rounded(.down)
        let start = noise(cell) * (period - 0.7)
        let local = time - cell * period - start
        let double = noise(cell, 2) > 0.72
        return max(lid(local), double ? lid(local - 0.26) : 0)
    }

    private static func lid(_ time: Double) -> Double {
        guard time > 0, time < 0.19 else { return 0 }
        return time < 0.07 ? smooth(time / 0.07) : smooth((0.19 - time) / 0.12)
    }

    /// Where it looks, -1...1 on both axes. The eyes jump and then rest, as eyes do.
    static func gaze(_ time: Double, every period: Double = 2.3) -> CGPoint {
        let cell = (time / period).rounded(.down)
        let from = target(cell - 1), to = target(cell)
        let step = smooth((time - cell * period) / 0.22)
        return CGPoint(x: from.x + (to.x - from.x) * step, y: from.y + (to.y - from.y) * step)
    }

    private static func target(_ cell: Double) -> CGPoint {
        guard noise(cell, 5) > 0.45 else { return .zero }  // straight ahead about half of the time
        return CGPoint(x: noise(cell, 7) * 2 - 1, y: noise(cell, 9) * 1.2 - 0.6)
    }

    /// 0 → 1 → 0 once in `period`, on for the share `on`, with `edge` seconds of transition.
    static func window(_ time: Double, period: Double, from start: Double, length: Double, edge: Double = 0.1) -> Double {
        let local = time.truncatingRemainder(dividingBy: period) - start
        return min(smooth(local / edge), smooth((length - local) / edge))
    }
}

private struct MascotPainter {
    let rig: MascotRig
    let pose: MascotPose
    let time: Double
    let size: CGSize

    /// How one sprite is moved: by a share of the picture's width, turned and scaled about an anchor inside its frame.
    struct Move {
        var x = 0.0
        var y = 0.0
        var scaleX = 1.0
        var scaleY = 1.0
        var degrees = 0.0
        var anchor = UnitPoint.center
        var opacity = 1.0
    }

    func draw(in context: GraphicsContext) {
        context.draw(Image(rig.body), in: CGRect(origin: .zero, size: size))
        if pose != .sleep { face(in: context) } else { sleep(in: context) }
        switch pose {
        case .happy, .excited, .flex: rays(in: context)
        case .streak:
            flame(in: context)
            rays(in: context)
        case .lift: sprite(.arm, armMove, in: context)
        case .eat: sprite(.prop, Move(degrees: -5 * bite, anchor: .bottomTrailing), in: context)
        case .water: splash(in: context)
        case .worried: sweat(in: context)
        case .cool: shine(in: context)
        case .trophy: glints(in: context)
        case .welcome, .sleep: break
        }
    }

    // MARK: Face

    private var gaze: CGPoint { MascotClock.gaze(time, every: pose == .worried ? 1.1 : 2.3) }

    private func face(in context: GraphicsContext) {
        let look = gaze
        let eyeX = look.x * 0.011, eyeY = look.y * 0.010
        switch pose {
        case .cool: return
        case .welcome, .flex, .lift:
            eye(.eyeL, as: rig.parts[.eyeL], closed: MascotClock.blink(time), x: eyeX, y: eyeY, in: context)
            winkingEye(x: eyeX, y: eyeY, in: context)
        case .happy, .trophy, .water, .eat:
            smilingEyes(x: eyeX, y: eyeY, in: context)
        default:
            let closed = MascotClock.blink(time)
            let glow = pose == .worried ? 1 : 1 + 0.035 * sin(time * 3.4)  // stars in the eyes twinkle
            for part in [MascotRig.Part.eyeL, .eyeR] {
                sprite(part, Move(x: eyeX, y: eyeY, scaleX: glow, scaleY: glow * (1 - 0.88 * closed)), in: context)
            }
        }
        mouth(x: eyeX * 0.6, y: eyeY * 0.6, in: context)
        if pose == .worried {
            let lift = -0.008 * (0.5 + 0.5 * sin(time * 1.9))
            sprite(.browL, Move(x: eyeX * 0.7, y: lift + eyeY * 0.5, degrees: -3 * sin(time * 1.9)), in: context)
            sprite(.browR, Move(x: eyeX * 0.7, y: lift + eyeY * 0.5, degrees: 3 * sin(time * 1.9)), in: context)
        }
    }

    /// One eye as `look`, squeezed towards a line while `closed` goes to 1.
    private func eye(
        _ place: MascotRig.Part, as look: MascotRig.Sprite?, closed: Double, x: Double, y: Double, in context: GraphicsContext
    ) {
        guard let frame = rig.parts[place]?.frame, let look else { return }
        sprite(look.image, frame: frame, Move(x: x, y: y, scaleY: 1 - 0.9 * closed), in: context)
    }

    /// The right eye is open like the left one and winks now and then; at the top of a rep it always does.
    private func winkingEye(x: Double, y: Double, in context: GraphicsContext) {
        guard let wink = rig.parts[.eyeR], let open = rig.parts[.eyeL] else { return }
        let amount = pose == .lift
            ? MascotClock.window(time, period: Self.rep, from: 1.25, length: 1.0)
            : MascotClock.window(time, period: 4.6, from: 2.6, length: 0.95)
        if amount > 0.5 {
            sprite(wink.image, frame: wink.frame, Move(scaleX: 0.8 + 0.2 * (amount * 2 - 1), scaleY: 0.25 + 0.75 * (amount * 2 - 1)), in: context)
        } else {
            // As large as the left eye, a touch narrower because the head is turned.
            let width = open.frame.width * 0.92, height = open.frame.height * 0.96
            let frame = CGRect(x: wink.frame.midX - width / 2, y: wink.frame.midY - height / 2, width: width, height: height)
            sprite(open.image, frame: frame, Move(x: x, y: y, scaleY: 1 - 0.9 * max(amount * 2, MascotClock.blink(time))), in: context)
        }
    }

    /// Eyes that smile (arcs) and open for a look around.
    private func smilingEyes(x: Double, y: Double, in context: GraphicsContext) {
        let period = pose == .happy ? 5.2 : 6.6
        let open = MascotClock.window(time, period: period, from: 1.6, length: pose == .happy ? 2.6 : 1.7, edge: 0.14)
        let laugh = 0.006 * sin(time * 5) * (1 - open)
        let bead = MascotRig.all[.welcome]?.parts[.eyeL]
        for part in [MascotRig.Part.eyeL, .eyeR] {
            guard let arc = rig.parts[part] else { continue }
            if open > 0.5, let bead {
                let width = arc.frame.width * 0.56
                let height = width * rig.aspect * (bead.frame.height / bead.frame.width) / (MascotRig.all[.welcome]?.aspect ?? 1)
                let frame = CGRect(x: arc.frame.midX - width / 2, y: arc.frame.midY - height / 2, width: width, height: height)
                let lid = max(2 - open * 2, MascotClock.blink(time))
                sprite(bead.image, frame: frame, Move(x: x, y: y, scaleY: 1 - 0.9 * lid), in: context)
            } else {
                sprite(arc.image, frame: arc.frame, Move(y: laugh, scaleY: 1 - 0.7 * open * 2), in: context)
            }
        }
    }

    private func mouth(x: Double, y: Double, in context: GraphicsContext) {
        var move = Move(x: x, y: y, anchor: .top)
        switch pose {
        case .eat:
            // Chews in bursts, between two bites.
            let chew = (1 - bite) * sin(time * 15)
            move = Move(x: 0.003 * chew, scaleX: 1 - 0.05 * chew, scaleY: 1 + 0.28 * chew)
        case .worried: move.x += 0.003 * sin(time * 21) * MascotClock.window(time, period: 3.4, from: 0.6, length: 0.9)
        case .lift: move.scaleX = 1 - 0.18 * effort
        case .welcome: move.scaleX = 1 + 0.06 * sin(time * 1.7)
        default:
            // An open mouth laughs: three quick beats, then a rest.
            let burst = MascotClock.window(time, period: 3.6, from: 0.3, length: 1.5, edge: 0.3)
            move.scaleY = 1 + 0.10 * burst * sin(time * 13) - 0.05 * (1 - burst)
        }
        sprite(.mouth, move, in: context)
    }

    // MARK: What each pose does

    /// Seconds for one rep.
    static let rep = 2.6

    /// 0 with the arm up, 1 with it lowered.
    private var lowered: Double {
        let local = time.truncatingRemainder(dividingBy: Self.rep)
        if local < 0.85 { return MascotClock.smooth(local / 0.85) }
        if local < 1.0 { return 1 }
        return 1 - MascotClock.smooth((local - 1.0) / 0.32)
    }

    private var effort: Double {
        MascotClock.window(time, period: Self.rep, from: 0.9, length: 0.5)
    }

    private var armMove: Move {
        Move(scaleX: 1, scaleY: 1 - 0.26 * lowered, degrees: 7 * lowered, anchor: UnitPoint(x: 0.4, y: 0.95))
    }

    /// The fork goes to the mouth and back.
    private var bite: Double { MascotClock.window(time, period: 3.8, from: 0.4, length: 1.2, edge: 0.35) }

    private func rays(in context: GraphicsContext) {
        let beat = 0.5 + 0.5 * sin(time * 4.4)
        sprite(.accent, Move(scaleX: 0.92 + 0.1 * beat, scaleY: 0.92 + 0.1 * beat, anchor: .bottomLeading, opacity: 0.75 + 0.25 * beat), in: context)
    }

    /// The tongues sway and the foot, held between the paws, stands still. Cut into rows that shift sideways, which
    /// needs no Metal shader (and no Metal toolchain on the build machines).
    private func flame(in context: GraphicsContext) {
        guard let part = rig.parts[.flame] else { return }
        let frame = rect(part.frame)
        let image = context.resolve(Image(part.image))
        let rows = 44
        let step = frame.height / Double(rows)
        for row in 0..<rows {
            let height = 1 - (Double(row) + 0.5) / Double(rows)
            let loose = MascotClock.smooth((height - 0.40) / 0.6)
            let sway = sin(height * 9 - time * 5.2) * 0.65 + sin(height * 15 - time * 8.3) * 0.35
            var layer = context
            // Half a point of overlap, or the seams show as lines.
            layer.clip(to: Path(CGRect(x: frame.minX - 20, y: frame.minY + Double(row) * step - 0.5, width: frame.width + 40, height: step + 1)))
            layer.draw(image, in: frame.offsetBy(dx: sway * loose * size.width * 0.012, dy: 0))
        }
    }

    private func splash(in context: GraphicsContext) {
        let jump = abs(sin(time * 2.1))
        sprite(.accent, Move(x: 0.006 * jump, y: -0.022 * jump, scaleX: 0.94 + 0.06 * jump, scaleY: 0.94 + 0.06 * jump, anchor: .bottomLeading), in: context)
        // Bubbles rise in the glass.
        for index in 0..<4 {
            let offset = Double(index) * 0.27
            let rise = (time * 0.42 + offset).truncatingRemainder(dividingBy: 1)
            let x = 0.595 + 0.028 * Double(index) + 0.004 * sin(time * 3 + offset * 9)
            let y = 0.83 - 0.15 * rise
            let radius = size.width * (0.0045 + 0.002 * MascotClock.noise(Double(index)))
            let spot = CGRect(x: x * size.width - radius, y: y * size.height - radius, width: radius * 2, height: radius * 2)
            context.stroke(Path(ellipseIn: spot), with: .color(.white.opacity(0.75 * sin(rise * .pi))), lineWidth: max(size.width * 0.002, 0.5))
        }
    }

    private func sweat(in context: GraphicsContext) {
        let fall = (time / 2.4).truncatingRemainder(dividingBy: 1)
        let slide = MascotClock.smooth((fall - 0.35) / 0.6)
        let scale = MascotClock.smooth(fall / 0.25)
        let width = size.width * 0.040 * scale, height = size.width * 0.068 * scale
        let top = CGPoint(x: 0.797 * size.width + 0.012 * size.width * slide, y: (0.375 + 0.11 * slide) * size.height)
        var drop = Path()
        drop.move(to: top)
        drop.addCurve(
            to: CGPoint(x: top.x, y: top.y + height), control1: CGPoint(x: top.x + width * 0.25, y: top.y + height * 0.4),
            control2: CGPoint(x: top.x + width * 1.05, y: top.y + height)
        )
        drop.addCurve(
            to: top, control1: CGPoint(x: top.x - width * 1.05, y: top.y + height), control2: CGPoint(x: top.x - width * 0.25, y: top.y + height * 0.4)
        )
        var layer = context
        layer.opacity = 1 - MascotClock.smooth((fall - 0.8) / 0.2)
        layer.fill(drop, with: .linearGradient(
            Gradient(colors: [MascotInk.water, MascotInk.waterDeep]), startPoint: top, endPoint: CGPoint(x: top.x, y: top.y + height)
        ))
        layer.fill(
            Path(ellipseIn: CGRect(x: top.x - width * 0.22, y: top.y + height * 0.45, width: width * 0.2, height: height * 0.24)),
            with: .color(.white.opacity(0.85))
        )
    }

    private func sleep(in context: GraphicsContext) {
        let breath = 0.5 - 0.5 * cos(time * 2 * .pi / 3.8)
        for part in [MascotRig.Part.eyeL, .eyeR] { sprite(part, Move(y: 0.004 * breath), in: context) }
        // The mouth, and the bubble that grows with every breath out.
        let mouth = CGPoint(x: 0.614 * size.width, y: 0.568 * size.height)
        let open = size.width * (0.016 + 0.004 * breath)
        context.fill(
            Path(ellipseIn: CGRect(x: mouth.x - open, y: mouth.y - open * 1.1, width: open * 2, height: open * 2.2)), with: .color(MascotInk.black)
        )
        context.fill(
            Path(ellipseIn: CGRect(x: mouth.x - open * 0.75, y: mouth.y, width: open * 1.5, height: open)), with: .color(MascotInk.tongue)
        )
        let radius = size.width * (0.018 + 0.030 * breath)
        let centre = CGPoint(x: mouth.x + radius * 1.15, y: mouth.y + radius * 0.1)
        let bubble = CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: bubble), with: .radialGradient(
            Gradient(colors: [.white.opacity(0.25), MascotInk.water.opacity(0.45), .white.opacity(0.7)]), center: centre, startRadius: 0, endRadius: radius
        ))
        context.fill(
            Path(ellipseIn: CGRect(x: centre.x - radius * 0.1, y: centre.y - radius * 0.68, width: radius * 0.5, height: radius * 0.34)),
            with: .color(.white.opacity(0.9))
        )
        for index in 0..<3 {
            let life = (time / 3.8 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            var letter = context
            letter.opacity = sin(life * .pi) * 0.9
            let point = CGPoint(
                x: (0.80 + 0.12 * life + 0.012 * sin(life * 9)) * size.width, y: (0.30 - 0.24 * life) * size.height
            )
            letter.draw(
                Text(verbatim: "z").font(.system(size: size.width * (0.05 + 0.055 * life), weight: .heavy, design: .rounded)).foregroundStyle(MascotInk.water),
                at: point
            )
        }
    }

    private func shine(in context: GraphicsContext) {
        let twinkle = 0.5 + 0.5 * sin(time * 2.6)
        sprite(.accent, Move(scaleX: 0.72 + 0.3 * twinkle, scaleY: 0.72 + 0.3 * twinkle, degrees: 10 * sin(time * 1.3)), in: context)
        // A light runs over both lenses every four seconds.
        let sweep = time.truncatingRemainder(dividingBy: 4.2) / 0.9
        guard sweep < 1 else { return }
        var lenses = Path()
        for lens in [CGRect(x: 0.394, y: 0.402, width: 0.206, height: 0.150), CGRect(x: 0.667, y: 0.350, width: 0.142, height: 0.148)] {
            lenses.addRoundedRect(in: rect(lens), cornerSize: CGSize(width: size.width * 0.05, height: size.width * 0.05), style: .continuous)
        }
        var layer = context
        layer.clip(to: lenses)
        let x = (0.34 + 0.56 * sweep) * size.width, band = size.width * 0.045
        var light = Path()
        light.move(to: CGPoint(x: x + band * 1.6, y: 0.33 * size.height))
        light.addLine(to: CGPoint(x: x + band * 2.8, y: 0.33 * size.height))
        light.addLine(to: CGPoint(x: x + band * 0.4, y: 0.58 * size.height))
        light.addLine(to: CGPoint(x: x - band * 0.8, y: 0.58 * size.height))
        layer.fill(light, with: .color(.white.opacity(0.55 * sin(sweep * .pi))))
    }

    /// Stars that flash on the gold, one after the other.
    private func glints(in context: GraphicsContext) {
        guard let star = MascotRig.all[.cool]?.parts[.accent]?.image else { return }
        let spots = [CGPoint(x: 0.37, y: 0.075), CGPoint(x: 0.60, y: 0.115), CGPoint(x: 0.50, y: 0.19)]
        for (index, spot) in spots.enumerated() {
            let life = (time / 2.4 + Double(index) * 0.34).truncatingRemainder(dividingBy: 1) / 0.45
            guard life < 1 else { continue }
            let glow = sin(life * .pi)
            let width = 0.17, height = width * rig.aspect * 1.32
            let frame = CGRect(x: spot.x - width / 2, y: spot.y - height / 2, width: width, height: height)
            sprite(star, frame: frame, Move(scaleX: glow, scaleY: glow, degrees: 40 * life), in: context)
        }
    }

    // MARK: Drawing

    private func rect(_ unit: CGRect) -> CGRect {
        CGRect(x: unit.minX * size.width, y: unit.minY * size.height, width: unit.width * size.width, height: unit.height * size.height)
    }

    private func sprite(_ part: MascotRig.Part, _ move: Move, in context: GraphicsContext) {
        guard let sprite = rig.parts[part] else { return }
        self.sprite(sprite.image, frame: sprite.frame, move, in: context)
    }

    private func sprite(_ image: String, frame: CGRect, _ move: Move, in context: GraphicsContext) {
        let place = rect(frame)
        let anchor = CGPoint(x: place.minX + place.width * move.anchor.x, y: place.minY + place.height * move.anchor.y)
        var layer = context
        layer.opacity = move.opacity
        layer.translateBy(x: anchor.x + move.x * size.width, y: anchor.y + move.y * size.width)
        layer.rotate(by: .degrees(move.degrees))
        layer.scaleBy(x: max(move.scaleX, 0.02), y: max(move.scaleY, 0.02))
        layer.draw(Image(image), in: place.offsetBy(dx: -anchor.x, dy: -anchor.y))
    }
}

/// Colours inside the artwork, the same in both appearances.
private enum MascotInk {
    static let black = Color(red: 0.08, green: 0.06, blue: 0.08)
    static let tongue = Color(red: 0.91, green: 0.42, blue: 0.47)
    static let water = Color(red: 0.66, green: 0.87, blue: 1.0)
    static let waterDeep = Color(red: 0.24, green: 0.62, blue: 0.95)
}

import DesignSystem
import SwiftUI
import UIKit

/// Moving water that fills its frame up to `level`: a paler swell behind the front wave, out of step with it, gives depth.
///
/// In Core Animation, not in SwiftUI: each wave is laid out once and the system slides it, with nothing to do for the main thread.
/// A SwiftUI shape with a gradient is painted anew by the CPU at every step, the whole tank of it, and the diary stuttered while
/// it scrolled (a gradient masked by a moving shape ends up the same).
struct WaterWaves: UIViewRepresentable {
    /// 0 empty, 1 full.
    let level: CGFloat
    let swell: Color
    /// From the top of the tank to its bottom, wherever the surface is.
    let water: [Gradient.Stop]
    /// Along the surface, from side to side; none by default.
    var edge: [Gradient.Stop] = []
    let isPaused: Bool

    func makeUIView(context: Context) -> WaterWavesView { WaterWavesView() }

    func updateUIView(_ view: WaterWavesView, context: Context) {
        let environment = context.environment
        view.paint(
            swell: swell.resolve(in: environment).cgColor,
            water: water.map { ($0.color.resolve(in: environment).cgColor, $0.location) },
            edge: edge.map { ($0.color.resolve(in: environment).cgColor, $0.location) }
        )
        view.show(level: level, animated: !environment.accessibilityReduceMotion)
        view.isPaused = isPaused
    }
}

final class WaterWavesView: UIView {
    private let swell = CAShapeLayer()
    private let water = CAGradientLayer()
    private let waterShape = CAShapeLayer()
    private let edge = CAGradientLayer()
    private let edgeShape = CAShapeLayer()
    private var level: CGFloat?
    private var laidOutSize = CGSize.zero

    var isPaused = true {
        didSet { if isPaused != oldValue { slide() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        water.mask = waterShape
        edge.mask = edgeShape
        edge.startPoint = CGPoint(x: 0, y: 0.5)
        edge.endPoint = CGPoint(x: 1, y: 0.5)
        edgeShape.fillColor = nil
        edgeShape.strokeColor = UIColor.black.cgColor
        edgeShape.lineWidth = 1.5
        for layer in [swell, water, edge] { self.layer.addSublayer(layer) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func paint(swell color: CGColor, water stops: [(CGColor, CGFloat)], edge edgeStops: [(CGColor, CGFloat)]) {
        withoutActions {
            swell.fillColor = color
            water.colors = stops.map(\.0)
            water.locations = stops.map { NSNumber(value: Double($0.1)) }
            edge.colors = edgeStops.map(\.0)
            edge.locations = edgeStops.map { NSNumber(value: Double($0.1)) }
            edge.isHidden = edgeStops.isEmpty
        }
    }

    /// The water rises or sinks to a new level; the first one is simply there.
    func show(level: CGFloat, animated: Bool) {
        guard level != self.level else { return }
        let rises = animated && self.level != nil
        self.level = level
        drawWaves(animated: rises)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize else { return }
        laidOutSize = bounds.size
        withoutActions { for layer in [swell, water, waterShape, edge, edgeShape] { layer.frame = bounds } }
        drawWaves(animated: false)
        slide()
    }

    private func drawWaves(animated: Bool) {
        guard let level, bounds.width > 0 else { return }
        let body = WaterSurface(level: level).path(in: bounds)
        let line = WaterSurface(level: level, edgeOnly: true).path(in: bounds)
        withoutActions {
            for (layer, path) in [(swell, body), (waterShape, body), (edgeShape, line)] {
                if animated {
                    // `DSMotion.draw`
                    let rise = CABasicAnimation(keyPath: "path")
                    rise.fromValue = layer.presentation()?.path ?? layer.path
                    rise.duration = 0.7
                    rise.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    layer.add(rise, forKey: "level")
                } else {
                    layer.removeAnimation(forKey: "level")
                }
                layer.path = path
            }
        }
    }

    /// The front wave runs to the left, the swell slower to the right.
    private func slide() {
        guard bounds.width > 0 else { return }
        let wavelength = bounds.width / WaterSurface.waves
        for (layer, from, to, period) in [
            (waterShape, wavelength, 0, WaterSurface.period), (edgeShape, wavelength, 0, WaterSurface.period),
            (swell, 0, wavelength, WaterSurface.period / 0.8),
        ] {
            layer.removeAnimation(forKey: "slide")
            guard !isPaused else { continue }
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = from
            slide.toValue = to
            slide.duration = period
            slide.repeatCount = .infinity
            // By the clock, so that it goes on where it would have been.
            slide.timeOffset = CACurrentMediaTime().truncatingRemainder(dividingBy: period)
            // Still there when the app comes back from the background.
            slide.isRemovedOnCompletion = false
            layer.add(slide, forKey: "slide")
        }
    }

    private func withoutActions(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// The water: a wave whose surface sits at `level` (0 empty, 1 full) of the height. It starts a wavelength before the frame,
/// so that it can slide that far to the right without a gap, and then looks as it did at the start.
struct WaterSurface {
    /// How many waves lie across the frame.
    static let waves: CGFloat = 1.5
    /// Seconds until a wave has moved by its own length.
    static let period: TimeInterval = 2.86

    var level: CGFloat
    /// Only the wavy surface line, for the highlight drawn along the top of the water.
    var edgeOnly = false

    /// The number of points depends on the width alone: paths of two levels blend into each other.
    func path(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        guard rect.width > 0 else { return path }
        let top = rect.minY + rect.height * (1 - level)
        let amplitude = 5 * sin(.pi * min(max(level, 0), 1))
        let wavelength = rect.width / Self.waves
        let start = rect.minX - wavelength
        // Whole steps that end exactly on the right edge.
        let steps = max(Int(((rect.maxX - start) / 4).rounded(.up)), 1)
        path.addLines(between: (0...steps).map { step in
            let x = (rect.maxX - start) * CGFloat(step) / CGFloat(steps)
            return CGPoint(x: start + x, y: top + amplitude * sin(x / wavelength * 2 * .pi))
        })
        guard !edgeOnly else { return path }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: start, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

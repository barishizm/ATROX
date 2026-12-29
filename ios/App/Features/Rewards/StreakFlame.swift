import DataKit
import DesignSystem
import SwiftUI

/// The flame of the day streak. Lit it has the colours of a real one: a red tip, an orange body and a yellow core that shines
/// through the opening of the symbol. On a freeze it stands in ice, which creeps up from the ground when the flame appears.
/// Grey while there is no streak.
struct StreakFlame: View {
    enum Look { case out, lit, frozen }

    /// Red into orange; the calendar of the week streak wears it too.
    static let fireGradient = LinearGradient(
        stops: [.init(color: DSColor.flameTip, location: 0.1), .init(color: DSColor.flameFill, location: 0.7)], startPoint: .top, endPoint: .bottom
    )

    /// The height of the type it stands beside.
    let size: CGFloat
    var look = Look.lit
    /// How far up the ice has come, 0…1.
    @State private var frost = 0.0

    var body: some View {
        ZStack {
            if look == .out {
                flame(DSColor.textTertiary)
            } else {
                fire.opacity(frost < 1 ? 1 : 0)
                ice.mask(alignment: .bottom) { Rectangle().scaleEffect(y: frost, anchor: .bottom).padding(-size * 0.2) }
            }
        }
        .onChange(of: look, initial: true) { _, look in
            withMotion(DSMotion.draw.delay(look == .frozen ? 0.35 : 0)) { frost = look == .frozen ? 1 : 0 }
        }
        .accessibilityHidden(true)
    }

    private func flame(_ style: some ShapeStyle) -> some View {
        Image(systemName: "flame.fill").font(DSFont.fitted(size)).foregroundStyle(style)
    }

    private func core(_ color: Color) -> some View {
        Ellipse().fill(color).frame(width: size * 0.5, height: size * 0.6).offset(y: size * 0.18)
    }

    private var fire: some View {
        flame(Self.fireGradient).background { core(DSColor.flameCore) }
    }

    private var ice: some View {
        flame(LinearGradient(
            stops: [.init(color: DSColor.iceTip, location: 0.05), .init(color: DSColor.iceFill, location: 0.45), .init(color: DSColor.iceDeep, location: 1)],
            startPoint: .top, endPoint: .bottom
        ))
        .background { core(DSColor.iceTip) }
        .overlay(alignment: .bottom) {
            IceCrystals()
                .fill(LinearGradient(colors: [DSColor.iceTip, DSColor.iceFill], startPoint: .top, endPoint: .bottom))
                .stroke(DSColor.iceDeep.opacity(0.7), lineWidth: size * 0.025)
                .frame(width: size * 1.1, height: size * 0.5)
                .offset(y: size * 0.04)
        }
    }
}

extension StreakFlame.Look {
    init(streak: Int, isFrozen: Bool) {
        self = streak == 0 ? .out : isFrozen ? .frozen : .lit
    }
}

/// Crystals grown around the foot of the flame, low in the middle, where its core shows.
private struct IceCrystals: Shape {
    func path(in rect: CGRect) -> Path {
        let crystals: [[(CGFloat, CGFloat)]] = [
            [(0.30, 1), (0.36, 0.72), (0.48, 0.56), (0.60, 0.74), (0.66, 1)],
            [(0.00, 1), (0.05, 0.42), (0.15, 0.12), (0.27, 0.46), (0.36, 1)],
            [(0.62, 1), (0.71, 0.34), (0.85, 0.00), (0.95, 0.40), (1.00, 1)],
        ]
        var path = Path()
        for crystal in crystals {
            path.addLines(crystal.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
        return path
    }
}

/// The freezes of the month as four snowflakes, the used ones faded, and what they do.
struct StreakFreezeCard: View {
    let left: Int
    let isFrozen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("streak.freeze.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Group { if left > 0 { Text("streak.freeze.left \(left)") } else { Text("streak.freeze.none") } }
                        .font(DSFont.footnote).foregroundStyle(left > 0 ? DSColor.ice : DSColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Spacing.sm) {
                    ForEach(0..<StreakHistory.freezesPerMonth, id: \.self) { index in
                        Image(systemName: "snowflake").font(DSFont.icon(.large))
                            .foregroundStyle(index < left ? DSColor.ice : DSColor.textTertiary.opacity(0.4))
                    }
                }
                .accessibilityHidden(true)
            }
            Group { if isFrozen { Text("streak.freeze.now") } else { Text("streak.freeze.explain \(StreakHistory.freezesPerMonth)") } }
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("streak-freezes")
    }
}

/// One short swell when something arrives: the flame on a new day, the bolt when XP lands.
struct ArrivalPulse: ViewModifier {
    let trigger: Int
    var anchor: UnitPoint = .center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : trigger) { view, scale in
            view.scaleEffect(scale, anchor: anchor)
        } keyframes: { _ in
            CubicKeyframe(1.35, duration: 0.14)
            SpringKeyframe(1, duration: 0.45, spring: .bouncy)
        }
    }
}

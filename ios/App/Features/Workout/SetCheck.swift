import DesignSystem
import SwiftUI

/// The ring that logs a set. Done: the green runs out from its middle and the check is written into it.
struct SetCheck: View {
    let isDone: Bool
    /// The set to do now.
    let isNext: Bool
    /// Without repetitions the ring cannot be ticked yet; it does not shine as if it could.
    let isReady: Bool
    @ScaledMetric(relativeTo: .title) private var size = 29.0

    var body: some View {
        ZStack {
            Circle().strokeBorder(isNext && isReady ? DSColor.accent : DSColor.textTertiary, lineWidth: isNext ? 3 : 2)
                .opacity(isDone ? 0 : 1)
            Circle().fill(DSColor.success).scaleEffect(isDone ? 1 : 0.001)
                .dsAnimation(isDone ? DSMotion.celebrate : DSMotion.state, value: isDone)
            CheckStroke().trim(from: 0, to: isDone ? 1 : 0)
                .stroke(DSColor.background, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
                .opacity(isDone ? 1 : 0)
                .dsAnimation(isDone ? DSMotion.move.delay(0.08) : DSMotion.press, value: isDone)
        }
        .frame(width: size, height: size)
    }
}

private struct CheckStroke: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.29, y: rect.minY + rect.height * 0.52))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.67))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.72, y: rect.minY + rect.height * 0.36))
        }
    }
}

/// Light that runs over a line once, from its number to its check, when the set is done (gold when it broke a record).
struct SetDoneSweep: View {
    let isDone: Bool
    let isRecord: Bool
    @State private var place = 1.4

    var body: some View {
        GeometryReader { proxy in
            let color = isRecord ? DSColor.highlightFill : DSColor.success
            LinearGradient(colors: [color.opacity(0), color.opacity(0.4), color.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: proxy.size.width * 0.7)
                .offset(x: proxy.size.width * place)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: isDone) { _, isDone in
            guard isDone else { return }
            place = -0.7
            withMotion(DSMotion.draw) { place = 1.4 }
        }
    }
}

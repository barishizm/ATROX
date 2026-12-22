import DesignSystem
import SwiftUI

/// The mascot with a speech bubble above its head: the "guide" voice of the signed-out flow.
struct MascotSpeech: View {
    let image: String
    let message: LocalizedStringKey
    var mascotWidth: CGFloat = 200

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var floating = false

    var body: some View {
        VStack(spacing: 0) {
            Text(message)
                .font(DSFont.headline)
                .foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.md)
                .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .accessibilityAddTraits(.isHeader)
                .scaleEffect(appeared ? 1 : 0.6, anchor: .bottom)
                .opacity(appeared ? 1 : 0)
                .animation(reduceMotion ? nil : DSMotion.celebrate.delay(0.2), value: appeared)
            BubbleTail()
                .fill(DSColor.surfaceRaised)
                .frame(width: 24, height: 12)
                .opacity(appeared ? 1 : 0)
                .animation(reduceMotion ? nil : DSMotion.state.delay(0.25), value: appeared)
                .accessibilityHidden(true)
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(width: mascotWidth)
                .padding(.top, Spacing.xs)
                // Hop in from below with a squash-and-stretch bounce, then float gently.
                .scaleEffect(x: appeared ? 1 : 0.8, y: appeared ? 1 : 0.6, anchor: .bottom)
                .offset(y: appeared ? (floating ? -6 : 0) : 60)
                .opacity(appeared ? 1 : 0)
                .animation(reduceMotion ? nil : DSMotion.celebrate, value: appeared)
                .animation(reduceMotion ? nil : DSMotion.loop(1.6), value: floating)
                .accessibilityHidden(true)
        }
        .onAppear {
            appeared = true
            if !reduceMotion {
                Task {
                    try? await Task.sleep(for: .milliseconds(700))
                    floating = true
                }
            }
        }
    }
}

/// Downward-pointing triangle that joins the bubble to the mascot.
private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

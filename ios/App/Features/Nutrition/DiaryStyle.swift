import DesignSystem
import SwiftUI

// The diary's shared ring, used by the calorie and fasting blocks.

/// A progress ring: the track with a faint dial inside, and the arc in the block's colour.
struct DiaryRing<Center: View>: View {
    let progress: Double
    var tint: Color
    /// Drawn in place of `tint` once the ring is past full (e.g. over the calorie target).
    var overTint: Color?
    var lineWidth: CGFloat = 14
    @ViewBuilder let center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(DSColor.separator, lineWidth: lineWidth)
            DiaryDial().padding(lineWidth + 6).foregroundStyle(DSColor.textPrimary.opacity(0.12))
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(progress > 1 ? (overTint ?? tint) : tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .dsAnimation(.easeOut(duration: 0.4), value: progress)
            center()
        }
    }
}

/// Sixty short ticks round the inside of a ring, every fifth one longer, like a watch dial.
struct DiaryDial: View {
    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            for index in 0..<60 {
                let angle = Double(index) / 60 * 2 * .pi
                let length: CGFloat = index.isMultiple(of: 5) ? 5 : 2.5
                let outer = CGPoint(x: middle.x + radius * sin(angle), y: middle.y - radius * cos(angle))
                let inner = CGPoint(x: middle.x + (radius - length) * sin(angle), y: middle.y - (radius - length) * cos(angle))
                var path = Path()
                path.move(to: outer)
                path.addLine(to: inner)
                context.stroke(path, with: .foreground, style: StrokeStyle(lineWidth: index.isMultiple(of: 5) ? 1.5 : 1, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

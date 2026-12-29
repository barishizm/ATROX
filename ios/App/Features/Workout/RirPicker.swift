import DesignSystem
import SwiftUI

/// Repetitions left in half steps: 0, 0.5 … 4 and the last stop, "4+" (stored as 4.5).
enum RirScale {
    static let stops = Array(stride(from: 0.0, through: 4.5, by: 0.5))

    /// The stop a value sits on: 0 for failure … 9 for "4+".
    static func index(_ value: Double) -> Int { min(max(Int((value * 2).rounded()), 0), stops.count - 1) }

    static func label(_ value: Double, locale: Locale) -> String {
        value >= 4.5 ? "4+" : value.formatted(.number.locale(locale).precision(.fractionLength(0...1)))
    }
}

/// How many repetitions were left: the scale, and under it what the chosen stop means in a few words.
struct RirPicker: View {
    /// Nil until something is chosen: the scale then stands without its thumb.
    @Binding var value: Double?
    /// Above the workout's keys, where every point is taken from the list of sets.
    var isCompact = false
    /// The finger is lifted: the chosen stop counts.
    var onEnded: () -> Void = {}
    @State private var showsInfo = false

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? Spacing.xs : Spacing.sm) {
            HStack {
                Text("addset.rir").font(isCompact ? DSFont.subheadline : DSFont.body).foregroundStyle(DSColor.textPrimary)
                Spacer()
                infoButton
            }
            // The button keeps its 44 points to tap; the line itself takes less.
            .frame(height: isCompact ? 28 : nil)
            RirSlider(value: $value, trackY: isCompact ? 40 : 52, onEnded: onEnded)
            description
        }
        .dynamicTypeSize(...(isCompact ? DynamicTypeSize.xxLarge : .accessibility5))
    }

    private var infoButton: some View {
        Button { showsInfo = true } label: {
            Image(systemName: "info.circle").font(DSFont.icon(.large, weight: .regular))
                .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(DSColor.textPrimary)
        .accessibilityLabel("addset.rir.info")
        .popover(isPresented: $showsInfo) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("addset.rir.info").font(DSFont.headline)
                Text("addset.rir.info.body").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            .padding(Spacing.md)
            .frame(width: 300)
            .presentationCompactAdaptation(.popover)
        }
    }

    @ViewBuilder
    private var description: some View {
        if isCompact {
            // Always two lines high, or the keys would move under the finger from one stop to the next.
            words.font(DSFont.subheadline).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            words.font(DSFont.body)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.top, Spacing.sm)
        }
    }

    private var words: Text {
        guard let value else { return Text("workout.rir.hint").foregroundStyle(DSColor.textSecondary) }
        let index = RirScale.index(value)
        let title = Text(LocalizedStringKey.dynamic("addset.rir.title.\(index)")).fontWeight(.semibold)
        let detail = Text(LocalizedStringKey.dynamic("addset.rir.detail.\(index)"))
        return Text("\(title) \(detail)").foregroundStyle(DSColor.textPrimary)
    }
}

/// Ten stops on one track that runs from a very dark blue at failure to grey at "easy", a dot per stop, the whole-number labels above
/// their own stops and a white thumb that snaps as it is dragged.
private struct RirSlider: View {
    @Binding var value: Double?
    let trackY: CGFloat
    let onEnded: () -> Void
    @Environment(\.locale) private var locale
    private let stops = RirScale.stops
    private let thumb: CGFloat = 30

    var body: some View {
        GeometryReader { proxy in
            let inset = thumb / 2
            let span = proxy.size.width - thumb
            let index = value.map(RirScale.index)
            let x = { (i: Int) in inset + span * CGFloat(i) / CGFloat(stops.count - 1) }
            ZStack(alignment: .topLeading) {
                ForEach(Array(stride(from: 0, to: stops.count, by: 2)) + [stops.count - 1], id: \.self) { i in
                    Text(verbatim: RirScale.label(stops[i], locale: locale))
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                        .fixedSize()
                        // Half a stop apart at the end: larger labels would lie on each other.
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .position(x: x(i), y: 10)
                }
                Capsule()
                    .fill(LinearGradient(colors: [DSColor.effortHard, DSColor.effortEasy], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 22)
                    .position(x: proxy.size.width / 2, y: trackY)
                ForEach(stops.indices, id: \.self) { i in
                    Circle().fill(Color.white.opacity(0.6)).frame(width: 5, height: 5).position(x: x(i), y: trackY)
                }
                if let index {
                    Circle().fill(.white)
                        .frame(width: thumb, height: thumb)
                        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                        .position(x: x(index), y: trackY)
                        .dsAnimation(DSMotion.state, value: index)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let raw = (drag.location.x - inset) / max(span, 1) * CGFloat(stops.count - 1)
                let picked = stops[min(max(Int(raw.rounded()), 0), stops.count - 1)]
                if picked != value { value = picked }
            }.onEnded { _ in onEnded() })
        }
        .frame(height: trackY + 18)
        .haptic(.selection, trigger: value)
        .accessibilityElement()
        .accessibilityLabel(Text("addset.rir"))
        .accessibilityValue(value.map { Text(verbatim: RirScale.label($0, locale: locale)) } ?? Text("workout.rir.none"))
        .accessibilityAdjustableAction { direction in
            let index = value.map(RirScale.index)
            switch direction {
            case .increment: value = stops[min(index.map { $0 + 1 } ?? 0, stops.count - 1)]
            case .decrement: value = stops[max((index ?? 0) - 1, 0)]
            @unknown default: return
            }
            onEnded()
        }
    }
}

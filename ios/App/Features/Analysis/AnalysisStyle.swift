import Charts
import DesignSystem
import SwiftUI

// The pieces the Analysis sections and detail pages share, on the app's flat ground (`workoutScreen()`).

extension View {
    /// The app's flat black ground; see `workoutScreen()`.
    func analysisScreen() -> some View { workoutScreen() }
}

/// A card with a headline and an optional control on the right; the body follows below.
struct AnalysisCard<Accessory: View, Content: View>: View {
    let title: LocalizedStringKey
    var identifier: String?
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    init(
        _ title: LocalizedStringKey, identifier: String? = nil,
        @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.identifier = identifier
        self.accessory = accessory
        self.content = content
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                    Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    accessory()
                }
                content()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// A small button that opens a menu: the current choice and an up-down chevron.
struct ChipMenu<Items: View>: View {
    let label: Text
    @ViewBuilder var items: () -> Items
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Menu { items() } label: {
            HStack(spacing: Spacing.xxs) {
                label.lineLimit(typeSize.isAccessibilitySize ? 3 : 1).multilineTextAlignment(.leading)
                Image(systemName: "chevron.up.chevron.down").font(DSFont.icon(.tiny)).accessibilityHidden(true)
            }
            .font(DSFont.footnote.weight(.semibold))
            .foregroundStyle(DSColor.onGlass)
            .padding(.horizontal, Spacing.sm + Spacing.xxs)
            .frame(minHeight: 32)
            .dsControlGlass(DSButtonShape())
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
    }
}

/// The figure a chart card leads with: a large number, its unit, and what it is (the date, or "sets this week").
struct AnalysisReadout: View {
    let value: String
    var unit: String?
    let caption: String
    var note: LocalizedStringKey?
    var noteTint: Color = DSColor.highlight
    /// A small caps label over the number ("AVERAGE"), as Health puts it.
    var eyebrow: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if let eyebrow {
                Text(eyebrow).dsLabel()
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: value).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText())
                if let unit, !unit.isEmpty {
                    Text(verbatim: unit).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                }
            }
            HStack(spacing: Spacing.sm) {
                Text(verbatim: caption).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                if let note {
                    Label(note, systemImage: "star.fill").labelStyle(.titleAndIcon)
                        .font(DSFont.footnote.weight(.semibold)).foregroundStyle(noteTint)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Quiet text in place of a chart that has too little data.
struct AnalysisEmptyText: View {
    let key: LocalizedStringKey

    var body: some View {
        Text(key).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A thin horizontal meter: a faint track and a rounded fill.
struct MeterBar: View {
    /// 0…1.
    let fraction: Double
    var tint: Color = DSColor.accent
    var height: CGFloat = 6
    /// False until the bar is on screen, so it fills from empty the first time it is seen.
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let value = shown ? fraction : 0
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DSColor.textPrimary.opacity(0.08))
                Capsule().fill(tint)
                    .frame(width: value > 0 ? max(height, proxy.size.width * min(value, 1)) : 0)
            }
        }
        .frame(height: height)
        .dsAnimation(DSMotion.move, value: fraction)
        .onAppear {
            guard !shown else { return }
            if reduceMotion { shown = true } else { withMotion(DSMotion.draw.delay(0.1)) { shown = true } }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// A selection tick each time a chart scrub lands on a different data point (not on every finger move, and not
    /// when the finger lifts).
    func scrubFeedback(_ date: Date?) -> some View {
        haptic(.selection, trigger: date, when: { _, new in new != nil })
    }

    /// Quiet chart axes: a trailing value axis with hairline grid, and a few date labels along the bottom.
    func analysisAxes(dates: Bool = true) -> some View {
        self
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(DSColor.separator)
                    AxisValueLabel().font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
            .chartXAxis {
                if dates {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        // Clear of the lowest number, which stands half under the last line.
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated), verticalSpacing: Spacing.sm)
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
            // The numbers stand side by side; the card's own figure says the value in large text.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// The scrubbing tag over a chart: the value and its date on a raised plate.
struct ScrubTag: View {
    let value: String
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            Text(date, format: .dateTime.day().month(.abbreviated).year()).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
    }
}

/// The soft fill under a line chart: the line's hue fading to nothing at the baseline.
enum ChartFill {
    static func under(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.01)], startPoint: .top, endPoint: .bottom)
    }
}

/// A second-level switch: plain words over the width, each with the same share, the picked one bright with a short accent bar
/// under it. It sits right under the section capsule without repeating its shape.
struct TextTabs<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> LocalizedStringKey
    let identifier: (Item) -> String
    @Namespace private var bar

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let isOn = item == selection
                Button {
                    guard !isOn else { return }
                    Haptics.play(.selection)
                    withMotion(DSMotion.move) { selection = item }
                } label: {
                    VStack(spacing: Spacing.xxs) {
                        Text(title(item)).font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(isOn ? DSColor.textPrimary : DSColor.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            // Up to five of them share one line.
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        ZStack {
                            if isOn { Capsule().fill(DSColor.accent).matchedGeometryEffect(id: "bar", in: bar) }
                        }
                        .frame(width: 20, height: 2)
                    }
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier(identifier(item))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A note that something is missing: icon and text in a dashed outline, so it reads as a gap to fill rather than data.
/// With an action the whole box is the button.
struct DashedNotice: View {
    let message: LocalizedStringKey
    var title: LocalizedStringKey?
    var systemImage = "info.circle"
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Image(systemName: systemImage).font(DSFont.headline).foregroundStyle(DSColor.highlight).accessibilityHidden(true)
                Text(title ?? message).font(title == nil ? DSFont.body : DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if title != nil {
                Text(message).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface.opacity(0.6), in: shape)
        .overlay(shape.strokeBorder(DSColor.separator, style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

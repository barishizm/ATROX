import Charts
import DesignSystem
import SwiftUI

// The Analysis tab follows the flat design of 2026-12-14 (no Liquid Glass): a plain black ground with no glow, opaque
// cards with a hairline, numbers first. `analysisScreen()` sets that up; these are the pieces its sections and detail
// pages share.

extension View {
    /// Plain black ground, no light, and DesignSystem cards, buttons and chrome drawn flat (`dsGlassSurfaces(false)`).
    /// The ground is always black, so the content is drawn in the dark scheme even when the app runs Light; otherwise
    /// the adaptive text colours turn dark on black.
    func analysisScreen() -> some View {
        self
            .dsGlassSurfaces(false)
            .scrollContentBackground(.hidden)
            .background(Color.black.ignoresSafeArea())
            .environment(\.colorScheme, .dark)
    }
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
                HStack(alignment: .center, spacing: Spacing.sm) {
                    Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.sm)
                    accessory()
                }
                content()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// A small capsule that opens a menu: the current choice and an up-down chevron.
struct ChipMenu<Items: View>: View {
    let label: Text
    @ViewBuilder var items: () -> Items

    var body: some View {
        Menu { items() } label: {
            HStack(spacing: Spacing.xxs) {
                label.lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .font(DSFont.footnote.weight(.semibold))
            .foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.sm)
            .frame(minHeight: 32)
            .dsChromeSurface(Capsule(), interactive: true)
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
                Text(eyebrow).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary).textCase(.uppercase)
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(verbatim: value).font(DSFont.display).foregroundStyle(DSColor.textPrimary)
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
        Text(key).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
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
        .dsAnimation(.snappy, value: fraction)
        .onAppear {
            guard !shown else { return }
            if reduceMotion { shown = true } else { withAnimation(.smooth(duration: 0.6).delay(0.1)) { shown = true } }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// A selection tick each time a chart scrub lands on a different data point (not on every finger move, and not
    /// when the finger lifts).
    func scrubFeedback(_ date: Date?) -> some View {
        sensoryFeedback(.selection, trigger: date) { _, new in new != nil }
    }

    /// Quiet chart axes: a trailing value axis with hairline grid, and a few date labels along the bottom.
    func analysisAxes(dates: Bool = true) -> some View {
        self
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(DSColor.separator)
                    AxisValueLabel().font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
            }
            .chartXAxis {
                if dates {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
    }
}

/// The scrubbing tag over a chart: the value and its date on a raised plate.
struct ScrubTag: View {
    let value: String
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: value).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            Text(date, format: .dateTime.day().month(.abbreviated).year()).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
    }
}

/// The soft fill under a line chart: the line's hue fading to nothing at the baseline.
enum ChartFill {
    static func under(_ tint: Color) -> LinearGradient {
        LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom)
    }
}

/// A second-level switch: plain words in a row, the picked one bright with a short accent bar under it. It sits
/// under the section capsule without repeating its shape.
struct TextTabs<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> LocalizedStringKey
    let identifier: (Item) -> String
    @Namespace private var bar

    var body: some View {
        HStack(spacing: Spacing.md) {
            ForEach(items) { item in
                let isOn = item == selection
                Button {
                    guard !isOn else { return }
                    Haptics.play(.selection)
                    withAnimation(.snappy) { selection = item }
                } label: {
                    VStack(spacing: Spacing.xxs) {
                        Text(title(item)).font(DSFont.footnote.weight(.semibold))
                            .foregroundStyle(isOn ? DSColor.textPrimary : DSColor.textSecondary)
                            .lineLimit(1)
                        ZStack {
                            if isOn { Capsule().fill(DSColor.accent).matchedGeometryEffect(id: "bar", in: bar) }
                        }
                        .frame(width: 14, height: 2)
                    }
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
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
                Text(message).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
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

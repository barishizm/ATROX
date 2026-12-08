import DataKit
import DesignSystem
import SwiftUI

/// A section title with an optional trailing action, like "Nutrition … More".
struct DiarySectionTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
    }
}

/// Today's water: a tank that fills toward the goal, and one centred row of cup sizes that log with a tap.
struct WaterCard: View {
    let model: NutritionModel
    @Environment(\.locale) private var locale
    @Environment(\.diaryTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The cup whose button is showing its confirmation.
    @State private var confirmed: Double?
    @State private var tick = 0

    /// `image` is the cup's illustration in the asset catalog.
    private static let cups: [(ml: Double, image: String, name: LocalizedStringKey, label: String)] = [
        (125, "WaterTea", "nutrition.water.cup.tea", "125 ml"),
        (250, "WaterGlass", "nutrition.water.cup.glass", "250 ml"),
        (500, "WaterLarge", "nutrition.water.cup.large", "500 ml"),
        (1000, "WaterJug", "nutrition.water.cup.jug", "1 L")
    ]

    /// 1 = the goal, where the water reaches the top of the card.
    private var progress: Double { model.waterMl / max(model.waterGoalMl, 1) }

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                tank
                Divider().overlay(DSColor.separator)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Self.cups, id: \.ml) { cup in cupButton(cup).frame(maxWidth: .infinity) }
                }
                .padding(.vertical, Spacing.md).padding(.horizontal, Spacing.xs)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sensoryFeedback(.success, trigger: tick)
        .accessibilityIdentifier("nutrition-water")
    }

    /// Water rises in it as the day's total grows, and reaches the top at the goal.
    private var tank: some View {
        let level = min(max(progress, 0), 1)
        let topShape = UnevenRoundedRectangle(topLeadingRadius: Radius.lg, topTrailingRadius: Radius.lg, style: .continuous)
        return ZStack {
            TimelineView(.animation(paused: reduceMotion)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate * 2.2
                ZStack {
                    // A paler swell behind the front wave, out of step with it, gives the water depth.
                    WaterSurface(level: level, phase: -phase * 0.8 + 1.7)
                        .fill(tint.opacity(0.35))
                    // Clear sky blue at the surface, deepening to real deep water below, never faded into the black.
                    WaterSurface(level: level, phase: phase)
                        .fill(LinearGradient(
                            stops: [
                                .init(color: tint, location: 0),
                                .init(color: tint.opacity(0.8), location: 0.3),
                                .init(color: DSColor.nutritionWaterDeep, location: 1)
                            ],
                            startPoint: .top, endPoint: .bottom
                        ))
                    WaterSurface(level: level, phase: phase, edgeOnly: true)
                        .stroke(
                            LinearGradient(colors: [.white.opacity(0.55), tint, .white.opacity(0.55)], startPoint: .leading, endPoint: .trailing),
                            lineWidth: 1.5
                        )
                }
                .animation(.easeInOut(duration: 1.1), value: level)
            }
            .clipShape(topShape)
            VStack(spacing: Spacing.sm) {
                Image(systemName: "drop.fill").font(.title).foregroundStyle(tint).accessibilityHidden(true)
                Text("nutrition.water.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Text(verbatim: liters(model.waterMl)).font(DSFont.display).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: model.waterMl))
                    .dsAnimation(.snappy, value: model.waterMl)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                // Drawn over the water as it rises, so it is lightened from the primary text rather than greyed.
                Text("nutrition.water.goal \(liters(model.waterGoalMl))").font(DSFont.callout).foregroundStyle(DSColor.textPrimary.opacity(0.78))
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.waterMl > 0 {
                Button { Task { await model.removeWater() } } label: {
                    Image(systemName: "arrow.uturn.backward").font(.callout.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                        .frame(width: 34, height: 34).glassEffect(Glass.regular.tint(dsGlassDim).interactive(), in: Circle())
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                }
                .padding(Spacing.xxs)
                .accessibilityLabel(Text("nutrition.water.undo"))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(maxHeight: .infinity)
        .frame(minHeight: 150)
    }

    private func cupButton(_ cup: (ml: Double, image: String, name: LocalizedStringKey, label: String)) -> some View {
        let done = confirmed == cup.ml
        return Button { add(cup.ml) } label: {
            VStack(spacing: Spacing.xs) {
                ZStack {
                    if done {
                        Image(systemName: "checkmark").font(.title3.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(cup.image).resizable().scaledToFit().frame(width: 36, height: 36)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .dsAnimation(.snappy, value: done)
                .frame(width: 52, height: 52)
                .glassEffect(done ? Glass.regular.tint(DSColor.success).interactive() : Glass.regular.interactive(), in: Circle())
                .accessibilityHidden(true)
                Text(cup.name).font(DSFont.footnote).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim: cup.label).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
            }
            .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(cup.name))
        .accessibilityValue(Text(verbatim: cup.label))
        .accessibilityHint(Text("nutrition.add.more"))
    }

    private func add(_ ml: Double) {
        Task { await model.addWater(ml: ml) }
        tick += 1
        withAnimation(.snappy) { confirmed = ml }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(.snappy) { if confirmed == ml { confirmed = nil } }
        }
    }

    private func liters(_ ml: Double) -> String {
        (ml / 1000).formatted(.number.precision(.fractionLength(2)).locale(locale)) + " L"
    }
}

/// The water: a wave whose surface sits at `level` (0 empty, 1 full) of the height.
private struct WaterSurface: Shape {
    var level: CGFloat
    var phase: Double
    /// Only the wavy surface line, for the highlight drawn along the top of the water.
    var edgeOnly = false

    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard level > 0.001 else { return path }
        let top = rect.height * (1 - level)
        let amplitude = 5 * sin(Double.pi * Double(min(level, 1)))
        for x in stride(from: rect.minX, through: rect.maxX, by: 4) {
            let y = top + amplitude * sin(Double(x / max(rect.width, 1)) * 2 * .pi * 1.5 + phase)
            if x == rect.minX {
                if edgeOnly { path.move(to: CGPoint(x: x, y: y)) } else {
                    path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        // The stride can stop short of the right edge; finish the surface there.
        path.addLine(to: CGPoint(x: rect.maxX, y: top + amplitude * sin(2 * .pi * 1.5 + phase)))
        guard !edgeOnly else { return path }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Fasting: a ring the size of the calorie ring, centred; start a plan, watch it fill, end it.
struct FastingCard: View {
    let model: NutritionModel
    let onStart: () -> Void
    @Environment(\.diaryTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Card {
            VStack(spacing: Spacing.md) {
                if let active = model.activeFast {
                    activeContent(active)
                } else {
                    idleContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
        .accessibilityIdentifier("nutrition-fasting")
    }

    private var idleContent: some View {
        VStack(spacing: Spacing.md) {
            Text("nutrition.fasting.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            ring(progress: 0) {
                Image(systemName: "hourglass").font(.system(size: 44)).foregroundStyle(tint).accessibilityHidden(true)
                    .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 4)), isActive: !reduceMotion)
            }
            Text("nutrition.fasting.subtitle").font(DSFont.callout).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
            if let last = model.lastFinishedFast, let end = last.input.endedAt {
                Text("nutrition.fasting.last \(Self.duration(end.timeIntervalSince(last.input.at)))")
                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            DiaryActionButton("nutrition.fasting.start", tint: tint) { onStart() }.accessibilityIdentifier("nutrition-fasting-start")
        }
    }

    private func activeContent(_ fast: DiaryLogSnapshot) -> some View {
        let planned = max(fast.input.quantity * 3600, 1)
        return VStack(spacing: Spacing.md) {
            Text(verbatim: fast.input.label).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = max(context.date.timeIntervalSince(fast.input.at), 0)
                VStack(spacing: Spacing.md) {
                    ring(progress: min(elapsed / planned, 1)) {
                        Text(verbatim: Self.clock(elapsed)).font(DSFont.numericMedium.monospacedDigit()).foregroundStyle(DSColor.textPrimary)
                            .minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, Spacing.md)
                    }
                    Text(elapsed >= planned ? "nutrition.fasting.done" : "nutrition.fasting.remaining \(Self.duration(planned - elapsed))")
                        .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                }
            }
            DiaryActionButton("nutrition.fasting.end", tint: tint) { Task { await model.endFast() } }.accessibilityIdentifier("nutrition-fasting-end")
        }
    }

    private func ring(progress: Double, @ViewBuilder center: @escaping () -> some View) -> some View {
        DiaryRing(progress: progress, tint: tint) { center() }
            .frame(width: 150, height: 150)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(Int(seconds / 60), 0)
        return "\(minutes / 60)h \(minutes % 60)m"
    }
}

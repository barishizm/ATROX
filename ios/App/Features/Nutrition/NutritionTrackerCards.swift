import DataKit
import DesignSystem
import SwiftUI

/// Today's water: a tank that fills toward the goal, and one centred row of cup sizes that log with a tap.
struct WaterCard: View {
    let model: NutritionModel
    let onGoal: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @Environment(\.diaryTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isTabSelected) private var isTabSelected
    @State private var isOnScreen = true
    /// The cup whose button is showing its confirmation.
    @State private var confirmed: Double?
    @State private var tick = 0

    private struct Cup: Identifiable {
        let ml: Double
        /// The cup's illustration in the asset catalog.
        let image: String
        let name: LocalizedStringKey
        var id: String { image }
    }

    private var unit: WaterUnit { WaterUnit(weightUnit: model.profile?.weightUnit) }

    private var cups: [Cup] {
        zip(unit.cupsMl, [
            ("WaterGlass", "nutrition.water.cup.glass"), ("WaterBottleSmall", "nutrition.water.cup.small"),
            ("WaterBottle", "nutrition.water.cup.bottle"), ("WaterBottleSport", "nutrition.water.cup.sport")
        ] as [(String, LocalizedStringKey)]).map { Cup(ml: $0, image: $1.0, name: $1.1) }
    }

    /// 1 = the goal, where the water reaches the top of the card.
    private var progress: Double { model.waterMl / max(model.waterGoalMl, 1) }

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                tank
                Divider().overlay(DSColor.separator)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(cups) { cup in cupButton(cup).frame(maxWidth: .infinity) }
                }
                .padding(.vertical, Spacing.md).padding(.horizontal, Spacing.xs)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sensoryFeedback(.success, trigger: tick)
        .screenIdentifier("nutrition-water")
    }

    /// Water rises in it as the day's total grows, and reaches the top at the goal.
    private var tank: some View {
        // An empty day still shows where the water comes in.
        let level = min(max(progress, 0.04), 1)
        let topShape = UnevenRoundedRectangle(topLeadingRadius: Radius.lg, topTrailingRadius: Radius.lg, style: .continuous)
        return ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !isTabSelected || !isOnScreen)) { context in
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
                .dsAnimation(DSMotion.draw, value: level)
            }
            .clipShape(topShape)
            // Still water while nobody sees it, like the mascot.
            .onGeometryChange(for: Bool.self, of: { proxy in
                proxy.bounds(of: .scrollView).map { $0.intersects(CGRect(origin: .zero, size: proxy.size)) } ?? true
            }, action: { isOnScreen = $0 })
            VStack(spacing: Spacing.sm) {
                Text(verbatim: amount(model.waterMl)).dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: model.waterMl))
                    .dsAnimation(DSMotion.move, value: model.waterMl)
                // Drawn over the water as it rises, so it keeps the full strength of the text.
                if model.isToday {
                    Button(action: onGoal) {
                        HStack(spacing: Spacing.xs) {
                            goalText
                            Image(systemName: "chevron.right").font(DSFont.icon(.small)).accessibilityHidden(true)
                        }
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("nutrition.water.goal.title"))
                    .accessibilityIdentifier("water-goal")
                } else {
                    goalText.padding(.top, Spacing.xs)
                }
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.waterMl > 0 {
                Button { Task { await model.removeWater(); announceTotal() } } label: {
                    Image(systemName: "arrow.uturn.backward").font(DSFont.icon(.regular)).foregroundStyle(DSColor.textPrimary)
                        .frame(width: 34, height: 34).dsChromeSurface(Circle(), interactive: true)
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

    private var goalText: some View {
        Text("nutrition.water.goal \(amount(model.waterGoalMl))").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            .contentTransition(.numericText(value: model.waterGoalMl))
            .dsAnimation(DSMotion.move, value: model.waterGoalMl)
    }

    private func cupButton(_ cup: Cup) -> some View {
        let done = confirmed == cup.ml
        let label = unit.cup(ml: cup.ml, locale: locale)
        return Button { add(cup.ml) } label: {
            VStack(spacing: Spacing.xs) {
                ZStack {
                    if done {
                        Image(systemName: "checkmark").font(DSFont.icon(.large)).foregroundStyle(DSColor.textPrimary)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Image(cup.image).resizable().scaledToFit().frame(width: 36, height: 36)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .dsAnimation(DSMotion.move, value: done)
                .frame(width: 52, height: 52)
                .background(done ? DSColor.success : DSColor.surfaceRaised, in: Circle())
                .accessibilityHidden(true)
                Text(cup.name).font(DSFont.footnote).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1, reservesSpace: typeSize.isAccessibilitySize).minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                Text(verbatim: label).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            // Four cups share the width of the page.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(cup.name))
        .accessibilityValue(Text(verbatim: label))
        .accessibilityHint(Text("nutrition.add.more"))
    }

    private func add(_ ml: Double) {
        Task { await model.addWater(ml: ml); announceTotal() }
        tick += 1
        withMotion(DSMotion.move) { confirmed = ml }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withMotion(DSMotion.move) { if confirmed == ml { confirmed = nil } }
        }
    }

    private func announceTotal() {
        AccessibilityNotification.Announcement("\(LocalizedText.string("nutrition.water.title", locale: locale)) \(amount(model.waterMl))").post()
    }

    private func amount(_ ml: Double) -> String { unit.total(ml: ml, locale: locale) }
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
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asksToEnd = false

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
        .screenIdentifier("nutrition-fasting")
    }

    private var idleContent: some View {
        VStack(spacing: Spacing.md) {
            Text("nutrition.fasting.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            ring(progress: 0) {
                Image(systemName: "hourglass").font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(tint).accessibilityHidden(true)
                    .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 4)), isActive: !reduceMotion)
            }
            if let last = model.lastFinishedFast, let end = last.input.endedAt {
                Text("nutrition.fasting.last \(Self.duration(end.timeIntervalSince(last.input.at), locale: locale))")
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
                    Text(elapsed >= planned ? "nutrition.fasting.done" : "nutrition.fasting.remaining \(Self.duration(planned - elapsed, locale: locale))")
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            }
            DiaryActionButton("nutrition.fasting.end", tint: tint) {
                // An ended fast cannot be picked up again: before the goal, hours of it hang on one tap.
                if Date().timeIntervalSince(fast.input.at) < planned { asksToEnd = true } else { Task { await model.endFast() } }
            }
            .accessibilityIdentifier("nutrition-fasting-end")
            .confirmationDialog("nutrition.fasting.end.confirm", isPresented: $asksToEnd, titleVisibility: .visible) {
                Button("nutrition.fasting.end", role: .destructive) { Task { await model.endFast() } }
            }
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

    static func duration(_ seconds: TimeInterval, locale: Locale) -> String {
        let minutes = max(Int(seconds / 60), 0)
        return minutes >= 60
            ? LocalizedText.string("history.duration.hours %lld %@", locale: locale, minutes / 60, String(format: "%02d", minutes % 60))
            : LocalizedText.string("history.duration.minutes %lld", locale: locale, minutes)
    }
}

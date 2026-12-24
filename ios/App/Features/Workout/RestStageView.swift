import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// What the rest is for: the set that follows.
struct RestNext: Equatable {
    let name: String
    let thumbnail: String?
    /// "80 kg × 8", nil while its numbers are still empty.
    let target: String?
    /// 2 of 4.
    let number: Int
    let count: Int
    /// What to load, for lifts on a bar with two sides.
    let load: Load?

    /// In the display unit.
    struct Load: Equatable {
        let bar: Double
        let perSide: [Double]
        /// What the bar weighs with them.
        let total: Double
        /// False when the owned plates do not make the weight; `total` is then the nearest they make.
        let isExact: Bool
    }
}

extension ActiveWorkoutModel {
    var restNext: RestNext? { restNext(defaults: .standard) }

    func restNext(defaults: UserDefaults) -> RestNext? {
        guard let id = currentSetId, let input = session.set(id)?.input, let card = cards.first(where: { $0.rows.contains { $0.id == id } }),
              let index = card.rows.firstIndex(where: { $0.id == id }) else { return nil }
        let item = item(of: card.ref)
        var load: RestNext.Load?
        if let item, input.weightKg > 0,
           let type = PlatePreferences.bar(for: item.id, equipment: item.equipment, loadConvention: item.loadConvention, defaults: defaults) {
            let bar = PlatePreferences.barWeight(type, unit: unit, defaults: defaults)
            let solution = PlateCalculator.solve(
                target: unit.loadValue(fromKilograms: input.weightKg), bar: bar,
                stock: PlatePreferences.stock(unit: PlatePreferences.plateUnit(unit), defaults: defaults)
            )
            if !solution.isBelowBar, !solution.best.platesPerSide.isEmpty {
                load = .init(bar: bar, perSide: solution.best.platesPerSide, total: solution.best.total, isExact: solution.isExact)
            }
        }
        return RestNext(
            name: card.name, thumbnail: item?.thumbnailName, target: input.hasWork ? targetText(input) : nil, number: index + 1,
            count: card.rows.count, load: load
        )
    }
}

/// The rest, large: opened from its bar, for a phone that lies on the bench. The marks of the ring go out with the time;
/// under it stands what to load meanwhile. It leaves by itself when the time is up.
struct RestStageView: View {
    let timer: RestTimerController
    let next: RestNext?
    let unit: WeightUnit

    var body: some View {
        RestStage(timer: timer, next: next, unit: unit)
            .background { StageLight().ignoresSafeArea() }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(DSColor.background)
            .screenIdentifier("rest-stage")
    }
}

/// The rest and the set that follows; beside the log on wide windows, where the next set stays when nobody rests.
struct RestStage: View {
    let timer: RestTimerController
    let next: RestNext?
    let unit: WeightUnit
    /// Taps out the last three seconds, where no other clock does.
    var counts = false
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                if timer.isRunning { clock.dsTransition(.opacity) }
                if let next { upNext(next) }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .dsAnimation(DSMotion.move, value: timer.isRunning)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var clock: some View {
        VStack(spacing: Spacing.lg) {
            ring
            HStack(spacing: Spacing.sm) {
                step(-RestTimerController.adjustStep, label: "−15", id: "rest-stage-minus")
                Button { Task { await timer.skip() } } label: {
                    Text("workout.rest.skip").font(DSFont.headline).foregroundStyle(DSColor.background)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                        .background(DSColor.textPrimary, in: DSButtonShape()).contentShape(DSButtonShape())
                }
                .accessibilityIdentifier("rest-stage-skip")
                step(RestTimerController.adjustStep, label: "+15", id: "rest-stage-plus")
            }
            .buttonStyle(PressScaleStyle())
        }
    }

    private var ring: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            RestRing(fraction: timer.fraction(at: context.date))
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            VStack(spacing: 0) {
                Text("workout.rest.title").font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                RestClock(timer: timer, hero: .clock, counts: counts)
                if let total = timer.run?.total {
                    Text("workout.rest.of \(RoutineDayView.clock(Int(total)))").font(DSFont.subheadline).monospacedDigit()
                        .foregroundStyle(DSColor.textSecondary)
                }
            }
            .lineLimit(1)
            // The ring is as wide as the phone: only the clock may grow in it.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(Spacing.xxl)
        }
        .frame(maxWidth: 320)
    }

    private func upNext(_ next: RestNext) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(spacing: Spacing.md) {
                    ExerciseThumbnail(fileName: next.thumbnail, size: 60)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("workout.rest.next.set \(next.number) \(next.count)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        Text(verbatim: next.name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(4)
                    }
                    Spacer(minLength: 0)
                }
                if let target = next.target {
                    Text(verbatim: target).dsHero(.number).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
                }
                if let load = next.load {
                    LoadedBar(plates: load.perSide)
                    // The bar is said, since the plates are only right for that one.
                    Text("workout.rest.plates.bar \(weight(load.bar)) \(PlateCalculatorView.summary(load.perSide, locale: locale))")
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                    if !load.isExact {
                        Text("workout.rest.plates.closest \(weight(load.total))").font(DSFont.subheadline).foregroundStyle(DSColor.warning)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rest-stage-next")
    }

    private func weight(_ value: Double) -> String { "\(PlateCalculatorView.format(value, locale: locale)) \(unit.symbol)" }

    private func step(_ seconds: TimeInterval, label: String, id: String) -> some View {
        Button { Task { await timer.adjust(by: seconds) } } label: {
            Text(verbatim: label).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button).background(DSColor.surfaceOverlay, in: DSButtonShape()).contentShape(DSButtonShape())
        }
        .accessibilityIdentifier(id)
    }
}

/// Sixty marks, one per sixtieth of the rest; they go out clockwise and the last one fades instead of jumping.
private struct RestRing: View {
    let fraction: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2
            let gone = (1 - fraction) * 60
            for mark in 0..<60 {
                let left = min(max(Double(mark) + 1 - gone, 0), 1)
                let isLong = mark.isMultiple(of: 15)
                let angle = Double(mark) / 60 * 2 * .pi - .pi / 2
                let inner = radius - (isLong ? 30 : 20) * (0.55 + 0.45 * left)
                let line = Path { path in
                    path.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                    path.addLine(to: CGPoint(x: center.x + cos(angle) * (radius - 3), y: center.y + sin(angle) * (radius - 3)))
                }
                let style = StrokeStyle(lineWidth: 5, lineCap: .round)
                context.stroke(line, with: .color(DSColor.surfaceOverlay), style: style)
                context.stroke(line, with: .color(DSColor.accent.opacity(left)), style: style)
            }
        }
        .accessibilityHidden(true)
    }
}

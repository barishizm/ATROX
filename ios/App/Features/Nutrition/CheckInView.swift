import Charts
import DataKit
import DesignSystem
import SwiftUI

/// The weekly look back: four weeks of food and weight on one page, and what they say about the target. Every day can be
/// taken out or put back, and the result moves with it.
struct CheckInView: View {
    let model: NutritionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var look: EnergyCheckIn?
    @State private var isLoaded = false
    @State private var isSaving = false
    @State private var failed = false
    @State private var weighs = false

    var body: some View {
        NavigationStack {
            Group {
                if let look {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.lg) {
                            if let result = look.result { outcome(result) } else { notYet(look) }
                            if look.weighIns.count > 1 { CheckInWeights(look: look, unit: unit) }
                            if !look.days.isEmpty {
                                CheckInDays(look: look) { date in
                                    Haptics.play(.selection)
                                    withMotion(DSMotion.move) { self.look?.toggle(date) }
                                }
                            }
                            Text("nutrition.checkin.disclaimer").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(Spacing.md)
                        .readableWidth()
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) { actions(look) }
                } else if isLoaded {
                    EmptyState(systemImage: "scalemass", title: "nutrition.checkin.none.title", message: "nutrition.checkin.none.message")
                } else {
                    LoadingState()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.checkin.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }.sharedBackgroundVisibility(.hidden)
            }
        }
        .task { await load() }
        .sheet(isPresented: $weighs, onDismiss: { Task { await model.reloadDiary(); await load() } }) {
            NavigationStack { AnalysisMeasurementsView(adding: true) }
        }
        .screenIdentifier("check-in")
    }

    private var unit: WeightUnit { model.profile?.weightUnit ?? .kilograms }

    private func load() async {
        // Days taken out or put back stay as they were chosen when a weigh-in was added in between.
        look = await model.makeCheckIn()?.keepingChoices(of: look)
        isLoaded = true
    }

    // MARK: What came out

    private func outcome(_ result: EnergyCheckIn.Result) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("nutrition.checkin.used").font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(rounded(result.measured), format: .number.locale(locale)).dsHero(.stage)
                        .contentTransition(.numericText(value: result.measured)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("nutrition.unit.kcal").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                }
                Text("nutrition.checkin.margin \(rounded(result.margin))").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("check-in-used")
            verdict(result)
        }
    }

    private func verdict(_ result: EnergyCheckIn.Result) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if result.changesTarget, let old = model.target?.values.calories {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        Text(old, format: .number.locale(locale)).font(DSFont.numericLarge).foregroundStyle(DSColor.textTertiary)
                        Image(systemName: "arrow.right").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                        Text(result.plan.values.calories, format: .number.locale(locale)).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText(value: Double(result.plan.values.calories)))
                        Text("nutrition.unit.kcal").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("nutrition.checkin.oldnew \(old) \(result.plan.values.calories)"))
                    Text(reason(result)).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    Text(result.plan.values.calories < old ? "nutrition.checkin.down" : "nutrition.checkin.up").font(DSFont.subheadline)
                        .foregroundStyle(DSColor.textPrimary)
                } else if result.isLosingTooFast {
                    EmptyView()
                } else if result.isHeld {
                    Label("nutrition.checkin.held.title", systemImage: "shield.fill").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text("nutrition.checkin.held.message").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                } else {
                    Label("nutrition.checkin.keep.title", systemImage: "checkmark.circle.fill").font(DSFont.headline).foregroundStyle(DSColor.success)
                    Text("nutrition.checkin.keep.message").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                }
                if result.isLosingTooFast {
                    Label("nutrition.checkin.toofast", systemImage: "exclamationmark.triangle.fill").font(DSFont.subheadline).foregroundStyle(DSColor.warning)
                }
                if result.plan.guards.contains(.floor), !result.isHeld {
                    Text("nutrition.checkin.floor").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("check-in-verdict")
    }

    private func reason(_ result: EnergyCheckIn.Result) -> LocalizedStringKey {
        let learned = Int(abs(result.learned).rounded())
        if learned == 0 { return "nutrition.checkin.same" }
        return result.learned < 0 ? "nutrition.checkin.less \(learned)" : "nutrition.checkin.more \(learned)"
    }

    private func rounded(_ value: Double) -> Int { Int((value / 10).rounded()) * 10 }

    // MARK: What is missing

    private func notYet(_ look: EnergyCheckIn) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if let until = waiting(look) {
                Text("nutrition.checkin.wait.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                Text("nutrition.checkin.wait.message \(until.formatted(.dateTime.day().month(.wide).locale(locale)))").font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
            } else {
                Text("nutrition.checkin.notyet.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                Text("nutrition.checkin.notyet.message").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            needed("nutrition.checkin.need.days", have: look.countedDays.count, of: EnergyCheckIn.neededDays)
            needed("nutrition.checkin.need.weighins", have: look.weighIns.count, of: EnergyCheckIn.neededWeighIns)
            if look.missing.contains(.span) { note("nutrition.checkin.need.span") }
            if look.missing.contains(.uncertain) { note("nutrition.checkin.need.uncertain") }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("check-in-missing")
    }

    private func waiting(_ look: EnergyCheckIn) -> Date? {
        look.missing.lazy.compactMap { if case .wait(let until) = $0 { until } else { nil } }.first
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "info.circle").font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
    }

    private func needed(_ title: LocalizedStringKey, have: Int, of total: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                Text(verbatim: "\(min(have, total)) / \(total)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(have)))
            }
            Capsule().fill(DSColor.surfaceRaised).frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule().fill(have >= total ? DSColor.success : DSColor.accent)
                            .frame(width: proxy.size.width * min(Double(have) / Double(total), 1))
                    }
                }
                .clipShape(Capsule())
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Answer

    @ViewBuilder
    private func actions(_ look: EnergyCheckIn) -> some View {
        VStack(spacing: Spacing.sm) {
            if failed { Text("nutrition.checkin.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
            if let result = look.result {
                if result.changesTarget {
                    PrimaryButton("nutrition.checkin.use") { answer(look, accepts: true) }.accessibilityIdentifier("check-in-use")
                    SecondaryButton("nutrition.checkin.leave") { answer(look, accepts: false) }.accessibilityIdentifier("check-in-leave")
                } else {
                    PrimaryButton("nutrition.change.ok") { answer(look, accepts: false) }.accessibilityIdentifier("check-in-ok")
                }
            } else {
                PrimaryButton("nutrition.checkin.weigh", systemImage: "scalemass") { weighs = true }.accessibilityIdentifier("check-in-weigh")
            }
        }
        .disabled(isSaving)
        .padding(Spacing.md)
        .readableWidth()
        .background(DSColor.background.ignoresSafeArea())
    }

    private func answer(_ look: EnergyCheckIn, accepts: Bool) {
        isSaving = true
        failed = false
        Task {
            let isSaved = await model.answer(look, accepts: accepts)
            isSaving = false
            guard isSaved else { failed = true; return }
            Haptics.play(accepts ? .success : .selection)
            dismiss()
        }
    }
}

/// The weigh-ins and the line through them. Drag over it to read a day.
private struct CheckInWeights: View {
    let look: EnergyCheckIn
    let unit: WeightUnit
    @Environment(\.locale) private var locale
    @State private var picked: Date?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text("nutrition.checkin.weight").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: caption).font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                        .contentTransition(.numericText())
                }
                Chart {
                    ForEach(look.weighIns, id: \.date) { weighIn in
                        PointMark(x: .value("day", weighIn.date), y: .value("weight", shown(weighIn.kg)))
                            .foregroundStyle(DSColor.accent.opacity(nearest == nil || nearest == weighIn ? 1 : 0.35)).symbolSize(28)
                    }
                    if let trend = look.trend, let first = look.weighIns.first, let last = look.weighIns.last {
                        ForEach([(first.date, trend.first), (last.date, trend.last)], id: \.0) { point in
                            LineMark(x: .value("day", point.0), y: .value("weight", shown(point.1)))
                                .foregroundStyle(DSColor.textPrimary).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXSelection(value: $picked)
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(locale)) } }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisGridLine().foregroundStyle(DSColor.separator); AxisValueLabel() } }
                .frame(height: 150)
                // The labels of the axes stand side by side.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .sensoryFeedback(.selection, trigger: nearest)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("nutrition.checkin.weight"))
        .accessibilityValue(Text(verbatim: caption))
    }

    private func shown(_ kg: Double) -> Double { unit == .pounds ? kg / 0.45359237 : kg }

    private var nearest: EnergyCheckIn.WeighIn? {
        guard let picked else { return nil }
        return look.weighIns.min { abs($0.date.timeIntervalSince(picked)) < abs($1.date.timeIntervalSince(picked)) }
    }

    private var caption: String {
        if let nearest {
            return "\(nearest.date.formatted(.dateTime.day().month(.abbreviated).locale(locale))): "
                + WeightFormat.string(kilograms: nearest.kg, unit: unit, locale: locale)
        }
        guard let trend = look.trend, let first = look.weighIns.first?.date, let last = look.weighIns.last?.date, last > first else { return "" }
        let weekly = (trend.last - trend.first) / (last.timeIntervalSince(first) / (7 * 86_400))
        let sign = weekly < 0 ? "−" : "+"
        return LocalizedText.string(
            "nutrition.checkin.perweek", locale: locale, sign + WeightFormat.string(kilograms: abs(weekly), unit: unit, locale: locale)
        )
    }
}

/// Four weeks as a calendar: how full a day is, and whether it counts.
private struct CheckInDays: View {
    let look: EnergyCheckIn
    let toggle: (Date) -> Void
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    private var fullest: Double { max(look.days.compactMap(\.calories).max() ?? 1, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text("nutrition.checkin.days").font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(look.countedDays.count) / \(look.days.count)").font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    .contentTransition(.numericText(value: Double(look.countedDays.count)))
                    .accessibilityIdentifier("check-in-counted")
            }
            Text("nutrition.checkin.days.hint").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: typeSize.isAccessibilitySize ? 4 : 7), spacing: Spacing.xs) {
                ForEach(look.days) { day in cell(day) }
            }
        }
    }

    private func cell(_ day: EnergyCheckIn.Day) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        let share = (day.calories ?? 0) / fullest
        return Button { toggle(day.date) } label: {
            VStack(spacing: 0) {
                Text(day.date, format: .dateTime.weekday(.narrow).locale(locale)).font(DSFont.footnote)
                Text(day.date, format: .dateTime.day().locale(locale)).font(DSFont.numericSmall)
            }
            .foregroundStyle(day.counts ? DSColor.textPrimary : DSColor.textTertiary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(alignment: .bottom) {
                GeometryReader { proxy in
                    Rectangle().fill(DSColor.nutritionGreen.opacity(day.counts ? 0.38 : 0.10))
                        .frame(height: proxy.size.height * share).frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .background(DSColor.surface)
            .clipShape(shape)
            .overlay {
                if day.calories != nil {
                    shape.strokeBorder(
                        day.counts ? DSColor.nutritionGreen : DSColor.textTertiary, style: StrokeStyle(lineWidth: 1, dash: day.counts ? [] : [4, 3])
                    )
                }
            }
        }
        .buttonStyle(PressScaleStyle())
        .disabled(day.calories == nil)
        .accessibilityLabel(Text(day.date, format: .dateTime.day().month(.wide).locale(locale)))
        .accessibilityValue(value(day))
        .accessibilityAddTraits(day.counts ? .isSelected : [])
        .accessibilityIdentifier("check-in-day")
    }

    private func value(_ day: EnergyCheckIn.Day) -> Text {
        guard let calories = day.calories else { return Text("nutrition.checkin.day.empty") }
        return Text("nutrition.checkin.day.kcal \(Int(calories.rounded()))")
    }
}

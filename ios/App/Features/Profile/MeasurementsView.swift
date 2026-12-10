import Charts
import DataKit
import DesignSystem
import SwiftUI

/// Weight history: the latest weigh-in as the headline, the trend you can scrub, Apple Health, and every entry
/// (swipe to delete). Same ground as the rest of the Profile tab.
struct MeasurementsView: View {
    let model: ProfileModel
    @State private var showingAdd = false
    @Environment(\.locale) private var locale

    var body: some View {
        List {
            if model.trendPoints.isEmpty {
                Section {
                    EmptyState(
                        systemImage: "chart.xyaxis.line", title: "measurements.empty.title",
                        message: "measurements.empty.message", actionTitle: "measurements.add"
                    ) { showingAdd = true }
                    .accessibilityIdentifier("measurements-empty")
                }
                .listRowBackground(Color.clear)
            } else {
                Section { hero }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if model.isHealthAvailable { healthSection }
            if !model.measurements.isEmpty {
                Section("measurements.history") {
                    ForEach(Array(model.measurements.enumerated()), id: \.element.id) { index, measurement in
                        row(measurement, previous: model.measurements.indices.contains(index + 1) ? model.measurements[index + 1] : nil)
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { model.measurements[$0].id }
                        Task { for id in ids { await model.deleteMeasurement(id: id) } }
                    }
                }
                .workoutListRow()
            }
        }
        .listStyle(.insetGrouped)
        .profileForm()
        .navigationTitle("measurements.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("measurements.add", systemImage: "plus") { showingAdd = true }
                    .accessibilityIdentifier("measurements-add")
            }
        }
        .sheet(isPresented: $showingAdd) { AddMeasurementSheet(model: model) }
        .accessibilityIdentifier("measurements-screen")
    }

    /// Latest weight, how it moved over the whole history, and the chart.
    private var hero: some View {
        let unit = model.weightUnit
        return Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(alignment: .top) {
                    if let latest = model.measurements.first {
                        AnalysisReadout(
                            value: unit.value(fromKilograms: latest.input.weightKg)
                                .formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                            unit: unit.symbol,
                            caption: latest.input.date.formatted(.dateTime.day().month(.wide).year().locale(locale))
                        )
                    }
                    Spacer(minLength: Spacing.sm)
                    if let change = model.weightChangeKg { changeChip(change) }
                }
                if model.trendPoints.count > 1 {
                    WeightChart(points: model.trendPoints, unit: unit)
                } else {
                    // One reading is a dot, not a trend: say what unlocks the chart instead.
                    Label("measurements.chart.needMore", systemImage: "chart.line.uptrend.xyaxis")
                        .font(DSFont.caption)
                        .foregroundStyle(DSColor.textSecondary)
                        .padding(.top, Spacing.xs)
                }
            }
        }
        .dsGlassSurfaces()
        .padding(.bottom, Spacing.sm)
    }

    /// The change since the first entry: neutral colour, a body-weight move is not good or bad by itself.
    private func changeChip(_ kilograms: Double) -> some View {
        let unit = model.weightUnit
        let value = unit.value(fromKilograms: kilograms)
            .formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()).locale(locale))
        return VStack(alignment: .trailing, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: kilograms > 0.05 ? "arrow.up.right" : (kilograms < -0.05 ? "arrow.down.right" : "arrow.right"))
                    .font(.caption.weight(.bold)).accessibilityHidden(true)
                Text(verbatim: "\(value) \(unit.symbol)").font(DSFont.numericSmall)
            }
            .foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
            .background(DSColor.textPrimary.opacity(0.08), in: Capsule())
            Text("measurements.change").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Apple Health (P023): importing is an explicit button; the permission sheet appears on its first press.
    private var healthSection: some View {
        Section {
            Button {
                Task { await model.syncWithHealth() }
            } label: {
                HStack(spacing: Spacing.md) {
                    ProfileIcon(systemImage: "heart.fill", tint: DSColor.error)
                    Text("measurements.health.sync").foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    if model.isSyncingHealth { ProgressView() }
                }
            }
            .disabled(model.isSyncingHealth)
            .accessibilityIdentifier("measurements-health-sync")
        } footer: {
            if let message = healthMessage {
                Text(message).accessibilityIdentifier("measurements-health-result")
            }
        }
        .workoutListRow()
    }

    private var healthMessage: LocalizedStringKey? {
        switch model.healthSync {
        case .imported(let count) where count > 0: "measurements.health.imported \(count)"
        case .imported: "measurements.health.none"
        case .failed: "measurements.health.failed"
        case nil: nil
        }
    }

    /// Date on the left, the weight and its step from the entry before on the right.
    private func row(_ measurement: MeasurementSnapshot, previous: MeasurementSnapshot?) -> some View {
        let unit = model.weightUnit
        return HStack(alignment: .firstTextBaseline) {
            Text(measurement.input.date, format: .dateTime.day().month().year().locale(locale))
                .foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            if let previous {
                let step = unit.value(fromKilograms: measurement.input.weightKg - previous.input.weightKg)
                if abs(step) >= 0.05 {
                    Text(verbatim: step.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()).locale(locale)))
                        .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
            }
            Text(verbatim: WeightFormat.string(kilograms: measurement.input.weightKg, unit: unit, locale: locale))
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
        }
        .frame(minHeight: HitTarget.minimum - 8)
    }
}

/// Body weight over time: a soft line with the area under it, quiet axes, and a tag that follows the finger.
struct WeightChart: View {
    let points: [WeightPoint]
    let unit: WeightUnit
    var height: CGFloat = 200
    @Environment(\.locale) private var locale
    @State private var selection: Date?

    private var selected: WeightPoint? {
        guard let selection else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selection)) < abs($1.date.timeIntervalSince(selection)) }
    }

    /// The lowest point a little under the data, so the fill reads as a band and not a block.
    private var yDomain: ClosedRange<Double> {
        let values = points.map { unit.value(fromKilograms: $0.kilograms) }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max((high - low) * 0.25, 1)
        return (low - pad)...(high + pad)
    }

    var body: some View {
        Chart {
            ForEach(points) { point in
                let value = unit.value(fromKilograms: point.kilograms)
                AreaMark(x: .value("Date", point.date), yStart: .value("Base", yDomain.lowerBound), yEnd: .value("Weight", value))
                    .foregroundStyle(ChartFill.under(DSColor.accent))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Date", point.date), y: .value("Weight", value))
                    .foregroundStyle(DSColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = points.last, selected == nil {
                PointMark(x: .value("Date", last.date), y: .value("Weight", unit.value(fromKilograms: last.kilograms)))
                    .foregroundStyle(DSColor.accent).symbolSize(48)
            }
            if let point = selected {
                RuleMark(x: .value("Date", point.date)).foregroundStyle(DSColor.textTertiary).lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ScrubTag(
                            value: WeightFormat.string(kilograms: point.kilograms, unit: unit, locale: locale), date: point.date
                        )
                    }
                PointMark(x: .value("Date", point.date), y: .value("Weight", unit.value(fromKilograms: point.kilograms)))
                    .foregroundStyle(DSColor.textPrimary).symbolSize(60)
            }
        }
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $selection)
        .scrubFeedback(selected?.date)
        .analysisAxes()
        .frame(height: height)
        .accessibilityLabel(Text("measurements.chart.title"))
        .dsChartDescriptor(ChartAccessibility.descriptor(
            title: String(localized: "measurements.chart.title", locale: locale),
            points: points.map { ChartSeriesPoint(date: $0.date, value: unit.value(fromKilograms: $0.kilograms)) },
            yTitle: String(localized: "measurements.chart.title", locale: locale), unit: unit.symbol, locale: locale))
        .accessibilityIdentifier("weight-chart")
    }
}

private struct AddMeasurementSheet: View {
    let model: ProfileModel
    @State private var weightText = ""
    @State private var date = Date()
    @State private var showsInvalid = false
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("measurements.add.weight")
                        TextField("", text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("measurement-weight")
                        Text(verbatim: model.weightUnit.symbol).foregroundStyle(DSColor.textSecondary)
                    }
                    DatePicker("measurements.add.date", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                .workoutListRow()
                if showsInvalid || model.actionFailed {
                    Text("measurements.add.invalid").font(DSFont.footnote).foregroundStyle(DSColor.error)
                }
            }
            .profileForm()
            .navigationTitle("measurements.add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("profile.edit.save", action: save)
                        .disabled(weightText.isEmpty || isSaving)
                        .accessibilityIdentifier("measurement-save")
                }
            }
            .task {
                if weightText.isEmpty, let kg = model.latestWeightKg {
                    weightText = model.weightUnit.value(fromKilograms: kg)
                        .formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let kg = WeightFormat.kilograms(from: weightText, unit: model.weightUnit, locale: locale),
              OnboardingRules.isValidWeight(kg: kg) else {
            showsInvalid = true
            return
        }
        showsInvalid = false
        isSaving = true
        Task {
            if await model.addMeasurement(weightKg: kg, date: date) { Haptics.play(.success); dismiss() }
            isSaving = false
        }
    }
}

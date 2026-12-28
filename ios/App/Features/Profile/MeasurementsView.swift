import Charts
import DataKit
import DesignSystem
import SwiftUI

/// Weight history: the latest weigh-in as the headline, the trend you can scrub, Apple Health, and every entry
/// (swipe to delete). Same ground as the rest of the Profile tab.
struct MeasurementsView: View {
    let model: ProfileModel
    @State private var showingAdd = false
    @State private var comparing = false
    @State private var deletingWithPhotos: UUID?
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppContainer.self) private var container

    var body: some View {
        List {
            if model.trendPoints.isEmpty {
                Section {
                    MascotState(
                        pose: .flex, title: "measurements.empty.title",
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
            if !latestTape.isEmpty { tapeSection }
            compareSection
            if model.isHealthAvailable { healthSection }
            if !model.measurements.isEmpty {
                Section("measurements.history") {
                    ForEach(Array(model.measurements.enumerated()), id: \.element.id) { index, measurement in
                        row(measurement, previous: model.measurements.indices.contains(index + 1) ? model.measurements[index + 1] : nil)
                    }
                    .onDelete { offsets in
                        guard let id = offsets.first.map({ model.measurements[$0].id }) else { return }
                        // Progress photos live only on this phone: they are not thrown away by a swipe.
                        if model.photoIndex[id]?.isEmpty == false { deletingWithPhotos = id } else { Task { await model.deleteMeasurement(id: id) } }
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
            DSToolbarItem(placement: .primaryAction) {
                Button("measurements.add", systemImage: "plus") { showingAdd = true }
                    .accessibilityIdentifier("measurements-add")
            }
        }
        .navigationDestination(isPresented: $showingAdd) { AddMeasurementView(model: model) }
        .confirmationDialog(
            "measurements.delete.photos.title", isPresented: Binding(get: { deletingWithPhotos != nil }, set: { if !$0 { deletingWithPhotos = nil } }),
            titleVisibility: .visible, presenting: deletingWithPhotos
        ) { id in
            Button("history.delete", role: .destructive) { Task { await model.deleteMeasurement(id: id) } }
        } message: { _ in
            Text("measurements.delete.photos.message")
        }
        .screenIdentifier("measurements-screen")
        // Weigh-ins Apple Health brought in while this screen is open.
        .onChange(of: container.dataRevision) { Task { await model.reloadMeasurements() } }
    }

    /// Latest weight, how it moved over the whole history, and the chart.
    private var hero: some View {
        let unit = model.weightUnit
        return Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                AdaptiveRow(spacing: Spacing.sm) {
                    if let latest = model.measurements.first {
                        AnalysisReadout(
                            value: unit.value(fromKilograms: latest.input.weightKg)
                                .formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                            unit: unit.symbol,
                            caption: latest.input.date.formatted(.dateTime.day().month(.wide).year().locale(locale))
                        )
                    }
                    if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                    if let change = model.weightChangeKg { changeChip(change) }
                }
                if model.trendPoints.count > 1 {
                    WeightChart(points: model.trendPoints, unit: unit)
                } else {
                    // One reading is a dot, not a trend: say what unlocks the chart instead.
                    Label("measurements.chart.needMore", systemImage: "chart.line.uptrend.xyaxis")
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                        .padding(.top, Spacing.xs)
                }
            }
        }
        .padding(.bottom, Spacing.sm)
    }

    /// The change since the first entry: neutral colour, a body-weight move is not good or bad by itself.
    private func changeChip(_ kilograms: Double) -> some View {
        let unit = model.weightUnit
        let value = unit.value(fromKilograms: kilograms)
            .formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()).locale(locale))
        return VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: kilograms > 0.05 ? "arrow.up.right" : (kilograms < -0.05 ? "arrow.down.right" : "arrow.right"))
                    .font(DSFont.icon(.small, weight: .bold)).accessibilityHidden(true)
                Text(verbatim: "\(value) \(unit.symbol)").font(DSFont.numericSmall)
            }
            .foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
            .background(DSColor.textPrimary.opacity(0.08), in: Capsule())
            Text("measurements.change").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// The newest reading of each tape site, with its step from the reading before it.
    private var latestTape: [(site: BodyCircumferences.Site, value: Double, step: Double?)] {
        BodyCircumferences.Site.allCases.compactMap { site in
            let readings = model.measurements.compactMap { $0.input.circumferences[site] }
            guard let value = readings.first else { return nil }
            return (site, value, readings.dropFirst().first.map { value - $0 })
        }
    }

    private var tapeSection: some View {
        let inches = model.lengthUnit == .feetInches
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).locale(locale)
        return Section("measurements.tape.title") {
            ForEach(latestTape, id: \.site) { row in
                HStack(alignment: .firstTextBaseline) {
                    Text(LocalizedStringKey.dynamic("measurements.site.\(row.site.rawValue)")).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    if let step = row.step, abs(step) >= 0.05 {
                        Text(verbatim: (inches ? step / 2.54 : step).formatted(format.sign(strategy: .always())))
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    Text(verbatim: "\((inches ? row.value / 2.54 : row.value).formatted(format)) \(inches ? "in" : "cm")")
                        .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                }
                .frame(minHeight: HitTarget.minimum - 8)
                .accessibilityElement(children: .combine)
            }
        }
        .workoutListRow()
        .accessibilityIdentifier("measurements-tape")
    }

    /// Apple Health (P023): connecting is one press (the permission sheet appears then); after that, weigh-ins entered
    /// in Health arrive by themselves and the row only says so.
    /// Only once two days have a photo of the same pose.
    @ViewBuilder
    private var compareSection: some View {
        let comparison = PhotoComparison(measurements: model.measurements, index: model.photoIndex)
        if comparison.isPossible {
            Section {
                Button {
                    Haptics.play(.light)
                    comparing = true
                } label: {
                    HStack(spacing: Spacing.md) {
                        ProfileIcon(systemImage: "photo.on.rectangle.angled")
                        Text("compare.photos").foregroundStyle(DSColor.textPrimary)
                        Spacer(minLength: Spacing.sm)
                        Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityIdentifier("measurements-compare")
            }
            .workoutListRow()
            .fullScreenCover(isPresented: $comparing) { model.compareView(comparison) }
        }
    }

    private var healthSection: some View {
        Section {
            if model.isHealthConnected {
                HStack(spacing: Spacing.md) {
                    ProfileIcon(systemImage: "heart.fill", tint: DSColor.error)
                    Text("measurements.health.connected").foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "checkmark").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                }
                .frame(minHeight: HitTarget.minimum - 8)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("measurements-health-connected")
            } else {
                Button {
                    Task { await model.connectHealth() }
                } label: {
                    HStack(spacing: Spacing.md) {
                        ProfileIcon(systemImage: "heart.fill", tint: DSColor.error)
                        Text("measurements.health.connect").foregroundStyle(DSColor.textPrimary)
                        Spacer(minLength: Spacing.sm)
                        if model.isConnectingHealth { ProgressView() }
                    }
                }
                .disabled(model.isConnectingHealth)
                .accessibilityIdentifier("measurements-health-connect")
            }
        }
        .workoutListRow()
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
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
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
                    .accessibilityHidden(true)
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
        // Room for the last dot: without it the dot sits on the numbers of the axis.
        .chartXScale(range: .plotDimension(startPadding: 6, endPadding: 10))
        .chartXSelection(value: $selection)
        .chartDrawsIn(0)
        .scrubFeedback(selected?.date)
        .analysisAxes()
        .frame(height: height)
        .accessibilityLabel(Text("measurements.chart.title"))
        .dsChartDescriptor(ChartAccessibility.descriptor(
            title: LocalizedText.text("measurements.chart.title", locale: locale),
            points: points.map { ChartSeriesPoint(date: $0.date, value: unit.value(fromKilograms: $0.kilograms)) },
            yTitle: LocalizedText.text("measurements.chart.title", locale: locale), unit: unit.symbol, locale: locale))
        .accessibilityIdentifier("weight-chart")
    }
}

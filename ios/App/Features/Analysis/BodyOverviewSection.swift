import DataKit
import DesignSystem
import SwiftUI

/// The body under the muscle figure: weight and BMI beside each other, body fat and lean mass once they were measured, then the
/// ways on as one list. What was never measured is a row that asks for it and no empty tile. BMI needs the profile height;
/// lean mass and FFMI need a body-fat reading.
struct BodyOverviewSection: View {
    let model: ProfileModel
    let onIdealPath: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("body.title")
            if let latest = model.measurements.first {
                TilePair {
                    weightTile(latest)
                    if let bmi = BodyComposition.bmi(weightKg: latest.input.weightKg, heightCm: heightCm) { bmiTile(bmi) }
                }
            }
            if let reading = fatReading, let fat = reading.input.bodyFatPct {
                TilePair {
                    fatTile(fat, on: reading.input.date)
                    leanTile(reading.input.weightKg, fat: fat)
                }
            }
            ways
            if hasPhotos { ProgressPhotosStrip(model: model).padding(.top, Spacing.sm + 4) }
        }
        .buttonStyle(PressScaleStyle())
        .screenIdentifier("body-overview")
    }

    // MARK: Values

    /// The newest weigh-in that carries a body-fat reading; its own weight goes into FFMI.
    private var fatReading: MeasurementSnapshot? { model.measurements.first { $0.input.bodyFatPct != nil } }
    private var heightCm: Double? { model.profile?.input.heightCm }
    private var hasPhotos: Bool { model.measurements.contains { !(model.photoIndex[$0.id] ?? []).isEmpty } }

    private func number(_ value: Double, digits: ClosedRange<Int> = 1...1) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    private func weight(_ kg: Double) -> String { number(model.weightUnit.value(fromKilograms: kg), digits: 0...1) }

    private func day(_ date: Date) -> some View {
        Text(date, format: .dateTime.day().month(.abbreviated).year().locale(locale)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }

    /// The weigh-ins of the last half year, oldest first.
    static func curve(_ measurements: [MeasurementSnapshot], now: Date = .now, calendar: Calendar = .current) -> [MiniLine.Point] {
        let start = calendar.date(byAdding: .month, value: -6, to: now) ?? now
        return measurements.filter { $0.input.date >= start }.sorted { $0.input.date < $1.input.date }
            .map { MiniLine.Point(x: $0.input.date.timeIntervalSinceReferenceDate, y: $0.input.weightKg) }
    }

    // MARK: Tiles

    private func weightTile(_ latest: MeasurementSnapshot) -> some View {
        let curve = Self.curve(model.measurements)
        return tile("body.stat.weight", value: weight(latest.input.weightKg), unit: Text(verbatim: model.weightUnit.symbol), id: "weight") {
            // Two kilograms at least: a glass of water is no slope.
            if curve.count > 1 { MiniLine(curve, span: 2).tilePicture() } else { day(latest.input.date) }
        }
    }

    /// The figure on the scale it belongs to, the healthy stretch brighter; the band in words beside it.
    private func bmiTile(_ bmi: Double) -> some View {
        let band = LocalizedStringKey.dynamic("body.bmi.\(BodyComposition.BMICategory(bmi: bmi).rawValue)")
        return tile("body.stat.bmi", value: number(bmi), unit: Text(band), id: "bmi") { MiniRange(bmi, usual: 18.5...25, scale: 15...35) }
    }

    private func fatTile(_ fat: Double, on date: Date) -> some View {
        tile("body.stat.fat", value: PercentFormat.text(fat, signed: false, locale: locale), unit: nil, id: "fat") { day(date) }
    }

    private func leanTile(_ weightKg: Double, fat: Double) -> some View {
        let lean = weightKg * (1 - fat / 100)
        return tile("body.stat.lean", value: weight(lean), unit: Text(verbatim: model.weightUnit.symbol), id: "ffmi") {
            if let ffmi = BodyComposition.ffmi(weightKg: weightKg, heightCm: heightCm, bodyFatPct: fat) {
                Text(verbatim: "FFMI \(number(ffmi))").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    private func tile(
        _ title: LocalizedStringKey, value: String, unit: Text?, id: String, @ViewBuilder company: @escaping () -> some View
    ) -> some View {
        NavigationLink(value: AnalysisRoute.measurements) { FigureTile(title: title, value: value, unit: unit, company: company) }
            .accessibilityIdentifier("body-stat-\(id)")
    }

    // MARK: Ways on

    private var ways: some View {
        ProfileGroup {
            if model.measurements.isEmpty {
                way("measurements.add", icon: "scalemass", route: .addMeasurement).accessibilityIdentifier("body-empty")
            } else {
                way("body.measurements", icon: "ruler", route: .measurements).accessibilityIdentifier("body-measurements")
            }
            ProfileDivider()
            Button(action: onIdealPath) { ProfileRowLabel("body.ideal", systemImage: "chart.line.uptrend.xyaxis") }
                .accessibilityIdentifier("body-ideal-path")
            if !model.measurements.isEmpty, fatReading == nil {
                ProfileDivider()
                way("body.fat.add", icon: "percent", route: .addMeasurement).accessibilityIdentifier("body-fat-add")
            }
            if !hasPhotos {
                ProfileDivider()
                way("body.photos.add", icon: "photo.on.rectangle.angled", route: .addMeasurement).accessibilityIdentifier("body-photos-empty")
            }
        }
        .buttonStyle(RowPressStyle())
    }

    private func way(_ title: LocalizedStringKey, icon: String, route: AnalysisRoute) -> some View {
        NavigationLink(value: route) { ProfileRowLabel(title, systemImage: icon) }
    }
}

/// The measurements screen (or straight its Add form) reached from Analysis. It shows the profile model the Analysis
/// tab already loaded (`AppContainer.analysisProfileModel`), so it opens without a wait; only without one does it load
/// its own.
struct AnalysisMeasurementsView: View {
    var adding = false
    @Environment(AppContainer.self) private var container
    @State private var model: ProfileModel?

    var body: some View {
        Group {
            if let model = model ?? container.analysisProfileModel {
                if adding { AddMeasurementView(model: model) } else { MeasurementsView(model: model) }
            } else {
                LoadingState()
            }
        }
        .task {
            guard model == nil, container.analysisProfileModel == nil else { return }
            guard let created = await container.makeProfileModel() else { return }
            await created.load()
            model = created
        }
    }
}

/// Progress photo sets, newest first: three small frames and the day each. Photos stay on the device (`ProgressPhotoStore`).
struct ProgressPhotosStrip: View {
    let model: ProfileModel
    @State private var viewing: PhotoRef?
    @State private var comparing = false
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var thumbWidth: CGFloat = 64

    struct PhotoRef: Identifiable, Hashable {
        let measurementId: UUID
        let pose: ProgressPose
        var id: String { "\(measurementId)-\(pose.rawValue)" }
    }

    private var sets: [MeasurementSnapshot] {
        Array(model.measurements.filter { !(model.photoIndex[$0.id] ?? []).isEmpty }.prefix(12))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            let comparison = PhotoComparison(measurements: model.measurements, index: model.photoIndex)
            WorkoutSectionTitle("measurements.photos") {
                if comparison.isPossible {
                    Button("compare.title") { Haptics.play(.light); comparing = true }
                        .buttonStyle(.dsGlass(.clear, size: .compact))
                        .accessibilityIdentifier("body-photos-compare")
                }
            }
            .fullScreenCover(isPresented: $comparing) { model.compareView(comparison) }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.md) {
                    ForEach(sets) { set in photoSet(set) }
                }
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("body-photos")
            if !comparison.isPossible {
                Text("compare.more").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .fullScreenCover(item: $viewing) { ref in
            PhotoViewer(image: model.photos.image(userId: model.userId, measurementId: ref.measurementId, pose: ref.pose))
        }
    }

    private func photoSet(_ set: MeasurementSnapshot) -> some View {
        let poses = model.photoIndex[set.id] ?? []
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                ForEach(ProgressPose.allCases.filter { poses.contains($0) }) { pose in
                    Button { viewing = PhotoRef(measurementId: set.id, pose: pose) } label: {
                        PhotoThumb(url: model.photos.url(userId: model.userId, measurementId: set.id, pose: pose))
                            .frame(width: thumbWidth, height: thumbWidth * 4 / 3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey.dynamic("measurements.pose.\(pose.rawValue)")))
                }
            }
            Text(set.input.date, format: .dateTime.day().month(.abbreviated).year().locale(locale))
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
    }
}

extension ProfileModel {
    func compareView(_ comparison: PhotoComparison) -> PhotoCompareView {
        PhotoCompareView(comparison: comparison, weightUnit: weightUnit) { [photos, userId] id, pose in
            photos.url(userId: userId, measurementId: id, pose: pose)
        }
    }
}

/// A small photo decoded off the main thread.
private struct PhotoThumb: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            .fill(DSColor.surfaceOverlay)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
            .task(id: url) {
                let path = url.path(percentEncoded: false)
                image = await Task.detached(priority: .utility) {
                    UIImage(contentsOfFile: path)?.preparingThumbnail(of: CGSize(width: 240, height: 320))
                }.value
            }
    }
}

/// One progress photo filling the screen.
private struct PhotoViewer: View {
    let image: UIImage?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                }
                .buttonStyle(.dsGlass(.clear, size: .icon))
                .environment(\.colorScheme, .dark)
            .accessibilityLabel(Text("common.done"))
            .padding(Spacing.md)
        }
    }
}

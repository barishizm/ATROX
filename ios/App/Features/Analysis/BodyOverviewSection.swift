import DataKit
import DesignSystem
import SwiftUI

/// The body under the muscle figure: weight, BMI, body fat and FFMI as four tiles, then the way into the measurements
/// and into the progress-against-expected view. Every tile opens the measurements screen. BMI needs the profile
/// height; FFMI also needs a body-fat reading. The tiles are the same size: only BMI carries a caption, its WHO band.
struct BodyOverviewSection: View {
    let model: ProfileModel
    let onIdealPath: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("body.title")
            LazyVGrid(columns: columns, spacing: Spacing.sm) {
                tile("body.stat.weight", value: weightText, unit: model.weightUnit.symbol, caption: nil, id: "weight")
                tile("body.stat.bmi", value: number(bmi), unit: nil, caption: bmiCaption, id: "bmi")
                tile("body.stat.fat", value: number(fatReading?.input.bodyFatPct), unit: "%", caption: nil, id: "fat")
                tile("body.stat.ffmi", value: number(ffmi), unit: nil, caption: nil, id: "ffmi")
            }
            NavigationLink(value: AnalysisRoute.measurements) {
                BodyLinkRow(systemImage: "ruler", title: "body.measurements")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("body-measurements")
            Button(action: onIdealPath) {
                BodyLinkRow(systemImage: "chart.line.uptrend.xyaxis", title: "body.ideal")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("body-ideal-path")
            if model.measurements.isEmpty {
                NavigationLink(value: AnalysisRoute.addMeasurement) {
                    DashedNotice(message: "body.empty.message", title: "body.empty.title")
                }
                .buttonStyle(.plain)
                .padding(.top, Spacing.xs)
                .accessibilityIdentifier("body-empty")
            }
            ProgressPhotosStrip(model: model)
                .padding(.top, Spacing.md)
        }
        .screenIdentifier("body-overview")
    }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: Spacing.sm, alignment: .top), count: count)
    }

    // MARK: Values

    private var latest: MeasurementSnapshot? { model.measurements.first }
    /// The newest weigh-in that carries a body-fat reading; its own weight goes into FFMI.
    private var fatReading: MeasurementSnapshot? { model.measurements.first { $0.input.bodyFatPct != nil } }
    private var heightCm: Double? { model.profile?.input.heightCm }
    private var bmi: Double? { BodyComposition.bmi(weightKg: latest?.input.weightKg, heightCm: heightCm) }
    private var ffmi: Double? {
        BodyComposition.ffmi(weightKg: fatReading?.input.weightKg, heightCm: heightCm, bodyFatPct: fatReading?.input.bodyFatPct)
    }

    private var weightText: String? {
        latest.map { model.weightUnit.value(fromKilograms: $0.input.weightKg).formatted(.number.precision(.fractionLength(0...1)).locale(locale)) }
    }

    private func number(_ value: Double?) -> String? {
        value.map { $0.formatted(.number.precision(.fractionLength(1)).locale(locale)) }
    }

    /// The WHO band under the BMI figure; the other tiles carry no caption, so all four stay the same size.
    private var bmiCaption: Text? {
        bmi.map { Text(LocalizedStringKey.dynamic("body.bmi.\(BodyComposition.BMICategory(bmi: $0).rawValue)")) }
    }

    // MARK: Tile

    private func tile(_ title: LocalizedStringKey, value: String?, unit: String?, caption: Text?, id: String) -> some View {
        NavigationLink(value: AnalysisRoute.measurements) {
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                        Text(verbatim: value ?? "--").font(DSFont.numericMedium)
                            .foregroundStyle(value == nil ? DSColor.textTertiary : DSColor.textPrimary)
                        if let unit { Text(verbatim: unit).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        // One line always, so every tile keeps the same height.
                        Group { if let caption { caption } else { Text(verbatim: "0").hidden() } }
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: Spacing.xs)
                        Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("body-stat-\(id)")
    }
}

/// A round icon, a title with one line under it, and a chevron: the rows that lead out of the body block.
struct BodyLinkRow: View {
    let systemImage: String
    let title: LocalizedStringKey
    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Card {
            HStack(spacing: Spacing.md) {
                // The largest text needs the width for the word.
                if !typeSize.isAccessibilitySize {
                    Image(systemName: systemImage).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                        .frame(width: iconSize, height: iconSize)
                        .background(DSColor.surfaceOverlay, in: Circle())
                        .accessibilityHidden(true)
                }
                Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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

/// Progress photo sets, newest first: three small frames and the day each. Empty, it is one dashed invitation that
/// opens the Add Measurements form. Photos stay on the device (`ProgressPhotoStore`).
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
            if sets.isEmpty {
                NavigationLink(value: AnalysisRoute.addMeasurement) { empty }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("body-photos-empty")
            } else {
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
        }
        .fullScreenCover(item: $viewing) { ref in
            PhotoViewer(image: model.photos.image(userId: model.userId, measurementId: ref.measurementId, pose: ref.pose))
        }
    }

    private var empty: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return VStack(spacing: Spacing.md) {
            Image(systemName: "photo.on.rectangle.angled").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                .frame(width: 56, height: 56).background(DSColor.surfaceOverlay, in: Circle())
                .accessibilityHidden(true)
            Text("body.photos.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity)
        .overlay(shape.strokeBorder(DSColor.separator, style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
        .contentShape(shape)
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

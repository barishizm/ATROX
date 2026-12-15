import DataKit
import DesignSystem
import SwiftUI

/// The body under the muscle figure: weight, BMI, body fat and FFMI as four tiles, then the way into the measurements
/// and into the progress-against-expected view. Every tile opens the measurements screen. BMI needs the profile
/// height; FFMI also needs a body-fat reading, and says so instead of guessing.
struct BodyOverviewSection: View {
    let model: ProfileModel
    let onIdealPath: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("body.title")
                .padding(.horizontal, Spacing.xs)
            LazyVGrid(columns: columns, spacing: Spacing.sm) {
                tile("body.stat.weight", value: weightText, unit: model.weightUnit.symbol, caption: dateCaption(latest), id: "weight")
                tile("body.stat.bmi", value: number(bmi), unit: nil, caption: bmi == nil ? needsHeight : dateCaption(latest), id: "bmi")
                tile("body.stat.fat", value: number(fatReading?.input.bodyFatPct), unit: "%", caption: dateCaption(fatReading), id: "fat")
                tile("body.stat.ffmi", value: number(ffmi), unit: nil, caption: ffmiCaption, id: "ffmi")
            }
            NavigationLink(value: AnalysisRoute.measurements) {
                BodyLinkRow(systemImage: "ruler", title: "body.measurements", subtitle: "body.measurements.subtitle")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("body-measurements")
            Button(action: onIdealPath) {
                BodyLinkRow(systemImage: "chart.line.uptrend.xyaxis", title: "body.ideal", subtitle: "body.ideal.subtitle")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("body-ideal-path")
            if model.measurements.isEmpty {
                DashedNotice(message: "body.empty.message", title: "body.empty.title").padding(.top, Spacing.xs)
                    .accessibilityIdentifier("body-empty")
            }
        }
        .accessibilityIdentifier("body-overview")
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

    private func dateCaption(_ measurement: MeasurementSnapshot?) -> Text? {
        measurement.map { Text($0.input.date, format: .dateTime.day().month(.abbreviated).locale(locale)) }
    }

    private var needsHeight: Text? { latest == nil ? nil : Text("body.stat.needsHeight") }

    private var ffmiCaption: Text? {
        guard ffmi == nil, latest != nil else { return nil }
        return heightCm == nil ? Text("body.stat.needsHeight") : Text("body.stat.needsFat")
    }

    // MARK: Tile

    private func tile(_ title: LocalizedStringKey, value: String?, unit: String?, caption: Text?, id: String) -> some View {
        NavigationLink(value: AnalysisRoute.measurements) {
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(title).font(DSFont.callout).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xxs) {
                        Text(verbatim: value ?? "--").font(DSFont.numericMedium)
                            .foregroundStyle(value == nil ? DSColor.textTertiary : DSColor.textPrimary)
                        if let unit { Text(verbatim: unit).font(DSFont.callout).foregroundStyle(DSColor.textSecondary) }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        (caption ?? Text(verbatim: "–")).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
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
    let subtitle: LocalizedStringKey
    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 44

    var body: some View {
        Card {
            HStack(spacing: Spacing.md) {
                Image(systemName: systemImage).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                    .frame(width: iconSize, height: iconSize)
                    .background(DSColor.surfaceOverlay, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text(subtitle).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Spacing.sm)
                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The measurements screen reached from Analysis; it loads its own profile model like the other pushed pages.
struct AnalysisMeasurementsView: View {
    @Environment(AppContainer.self) private var container
    @State private var model: ProfileModel?

    var body: some View {
        Group {
            if let model {
                MeasurementsView(model: model)
            } else {
                LoadingState()
            }
        }
        .task {
            guard model == nil, let created = await container.makeProfileModel() else { return }
            await created.load()
            model = created
        }
    }
}

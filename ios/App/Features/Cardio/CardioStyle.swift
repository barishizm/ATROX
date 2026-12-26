import DataKit
import DesignSystem
import SwiftUI

extension CardioKind {
    var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
    var titleKey: String { "cardio.kind.\(rawValue)" }

    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .run: "figure.run"
        case .bike: "figure.indoor.cycle"
        case .elliptical: "figure.elliptical"
        case .row: "figure.indoor.rowing"
        case .stairs: "figure.stair.stepper"
        case .rope: "figure.jumprope"
        case .swim: "figure.pool.swim"
        case .other: "figure.mixed.cardio"
        }
    }
}

extension CardioEffort {
    var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
    private var titleKey: String { "cardio.effort.\(rawValue)" }
    /// How it feels, by the talk test.
    var hint: LocalizedStringKey { LocalizedStringKey(titleKey + ".hint") }
}

/// Texts of a session, in the language and units of the app.
struct CardioFormat {
    let locale: Locale
    let usesMiles: Bool

    static let metersPerMile = 1_609.344
    private var metersPerUnit: Double { usesMiles ? Self.metersPerMile : 1_000 }
    var distanceUnit: String { usesMiles ? "mi" : "km" }

    func distance(fromMeters meters: Double) -> Double { meters / metersPerUnit }
    func meters(fromDistance distance: Double) -> Double { distance * metersPerUnit }

    func minutes(_ minutes: Int) -> String { LocalizedText.string("history.duration.minutes %lld", locale: locale, minutes) }

    func title(_ input: CardioInput) -> String { input.name ?? LocalizedText.string(input.kind.titleKey, locale: locale) }

    /// "30 min · 5.2 km · ≈ 240 kcal"
    func summary(_ session: CardioSession) -> String {
        var parts = [minutes(session.input.minutes)]
        if let meters = session.input.distanceMeters {
            let number = distance(fromMeters: meters).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            parts.append("\(number) \(distanceUnit)")
        }
        if let kcal = session.kcal { parts.append("≈ \(kcal.formatted(.number.locale(locale))) kcal") }
        return parts.joined(separator: " · ")
    }
}

/// The figure of a kind on a round ground.
struct CardioIcon: View {
    let kind: CardioKind

    var body: some View {
        Image(systemName: kind.symbol)
            .font(DSFont.icon(.large)).foregroundStyle(DSColor.textPrimary)
            .frame(width: HitTarget.minimum, height: HitTarget.minimum)
            .background(DSColor.surfaceOverlay, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Icon, name and figures of one session.
struct CardioRow: View {
    let session: CardioSession
    var showsDate = false
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let format = CardioFormat(locale: locale, usesMiles: container.cardio.usesMiles)
        HStack(spacing: Spacing.sm + 4) {
            if !typeSize.isAccessibilitySize { CardioIcon(kind: session.input.kind) }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                    Text(verbatim: format.title(session.input)).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsDate {
                        Text(session.input.startedAt, format: .dateTime.day().month(.abbreviated))
                            .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                    }
                }
                Text(verbatim: format.summary(session)).font(DSFont.subheadline).monospacedDigit().foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("cardio-row")
    }
}

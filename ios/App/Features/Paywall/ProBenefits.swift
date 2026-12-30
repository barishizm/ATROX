import DesignSystem
import SwiftUI

/// The four things people get Pro for, drawn in white lines like the icons of the tab bar. The locked thing that was tapped stands
/// first.
struct ProBenefits: View {
    static let count = 4

    let asked: ProFeature?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many icons are drawn already.
    @State private var drawn = 0

    var body: some View {
        let shown = Self.features(asked: asked)
        layout {
            ForEach(Array(shown.enumerated()), id: \.element) { index, feature in cell(feature, isDrawn: index < drawn) }
        }
        .task {
            for index in shown.indices {
                try? await Task.sleep(for: .milliseconds(index == 0 ? 250 : 130))
                drawn = index + 1
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall-benefits")
    }

    /// Four beside each other; larger words need the line for themselves.
    private var isList: Bool { typeSize > .xLarge }
    private var layout: AnyLayout {
        isList ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm)) : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.xs))
    }

    private func cell(_ feature: ProFeature, isDrawn: Bool) -> some View {
        let inner = isList ? AnyLayout(HStackLayout(spacing: Spacing.md)) : AnyLayout(VStackLayout(spacing: Spacing.xs))
        return inner {
            Image(systemName: Self.symbol(feature)).font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.textPrimary)
                .symbolEffect(.drawOn.individually, isActive: !isDrawn && !reduceMotion)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: 52, height: 44)
                .accessibilityHidden(true)
            Text(Self.title(feature)).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(isList ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: isList ? .leading : .top)
        .accessibilityElement(children: .combine)
    }

    static func features(asked: ProFeature?) -> [ProFeature] {
        let usual: [ProFeature] = [.coachUnlimited, .foodAnalysisUnlimited, .forecast, .recoveryTimes]
        guard let asked else { return usual }
        return Array(([asked] + usual.filter { $0 != asked }).prefix(count))
    }

    static func title(_ feature: ProFeature) -> LocalizedStringKey {
        switch feature {
        case .coachUnlimited: "paywall.line.coach"
        case .proactiveCoach: "paywall.line.comments"
        case .forecast: "paywall.line.forecast"
        case .recoveryTimes: "paywall.line.recovery"
        case .allReferenceGroups: "paywall.line.groups"
        case .foodAnalysisUnlimited: "paywall.line.photo"
        case .fullInsightHistory: "paywall.line.insights"
        case .advancedShareCards: "paywall.line.cards"
        }
    }

    private static func symbol(_ feature: ProFeature) -> String {
        switch feature {
        case .coachUnlimited: AppTab.coach.systemImage
        case .proactiveCoach: "text.bubble"
        case .forecast: AppTab.analysis.systemImage
        case .recoveryTimes: "timer"
        case .allReferenceGroups: "person.3"
        case .foodAnalysisUnlimited: "camera"
        case .fullInsightHistory: "lightbulb"
        case .advancedShareCards: "square.on.square"
        }
    }
}

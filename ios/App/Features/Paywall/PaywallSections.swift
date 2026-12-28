import DesignSystem
import SwiftUI

/// How the free trial goes, day by day, before it is started: what opens, when the reminder comes, when money is taken.
struct TrialTimeline: View {
    let plan: TrialPlan
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 32

    private struct Step: Identifiable {
        let id: Int
        let icon: String
        let title: Text
        let detail: Text
    }

    private var steps: [Step] {
        var steps = [Step(id: 0, icon: "lock.open.fill", title: Text("trial.today"), detail: Text("trial.today.detail"))]
        if let day = plan.reminderDay {
            steps.append(Step(id: 1, icon: "bell.fill", title: Text("trial.day \(day)"), detail: Text("trial.reminder.detail")))
        }
        let end = plan.date(ofDay: plan.days).formatted(.dateTime.day().month(.wide).locale(locale))
        steps.append(Step(id: 2, icon: "creditcard.fill", title: Text("trial.day \(plan.days)"), detail: Text("trial.end.detail \(plan.price) \(end)")))
        return steps
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("trial.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(steps) { step in row(step, isLast: step.id == steps.last?.id) }
            }
        }
        .accessibilityIdentifier("paywall-timeline")
    }

    private func row(_ step: Step, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Image(systemName: step.icon).font(DSFont.footnote.weight(.bold))
                .foregroundStyle(step.id == 0 ? DSColor.onAccent : DSColor.accent)
                .frame(width: dot, height: dot)
                .background(step.id == 0 ? AnyShapeStyle(DSColor.accentFill) : AnyShapeStyle(DSColor.surfaceRaised), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                step.title.font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                step.detail.font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Spacing.xs)
            .padding(.bottom, isLast ? 0 : Spacing.lg)
        }
        // The line runs from dot to dot, bright where the trial is free.
        .background(alignment: .topLeading) {
            if !isLast {
                LinearGradient(colors: [DSColor.accentFill, DSColor.accentFill.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    .frame(width: 3)
                    .padding(.top, dot)
                    .padding(.leading, (dot - 3) / 2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// What is free and what Pro adds, line by line. Free comes first and is not made to look small: logging and the score
/// stay free. Every line is something the app does today.
struct PlanComparison: View {
    /// The locked thing that was tapped stands on top.
    let asked: ProFeature?
    @ScaledMetric(relativeTo: .callout) private var column: CGFloat = 70
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Two columns of numbers leave no room for the words at the accessibility sizes: the values go below them.
    private var isStacked: Bool { typeSize.isAccessibilitySize }

    private enum Value { case yes, no, count(Int) }

    private struct Line: Identifiable {
        let id: String
        let free: Value
        let pro: Value
        var features: Set<ProFeature> = []
        var title: LocalizedStringKey { LocalizedStringKey("paywall.line." + id) }
    }

    private static let lines = [
        Line(id: "coach", free: .count(5), pro: .count(100), features: [.coachUnlimited]),
        Line(id: "comments", free: .no, pro: .yes, features: [.proactiveCoach]),
        Line(id: "forecast", free: .no, pro: .yes, features: [.forecast]),
        Line(id: "recovery", free: .no, pro: .yes, features: [.recoveryTimes]),
        Line(id: "groups", free: .count(1), pro: .count(3), features: [.allReferenceGroups]),
        Line(id: "photo", free: .no, pro: .yes, features: [.foodAnalysisUnlimited]),
        Line(id: "insights", free: .no, pro: .yes, features: [.fullInsightHistory]),
        Line(id: "cards", free: .count(2), pro: .count(4), features: [.advancedShareCards]),
        Line(id: "logging", free: .yes, pro: .yes),
        Line(id: "score", free: .yes, pro: .yes),
    ]

    private var sorted: [Line] {
        guard let asked else { return Self.lines }
        return Self.lines.filter { $0.features.contains(asked) } + Self.lines.filter { !$0.features.contains(asked) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text("paywall.compare.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.sm)
                if !isStacked {
                    Text("paywall.compare.free").foregroundStyle(DSColor.textSecondary).frame(width: column)
                    Text(verbatim: "Pro").foregroundStyle(DSColor.accent).frame(width: column)
                }
            }
            .font(DSFont.subheadline.weight(.bold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.bottom, Spacing.sm)
            ForEach(sorted) { line in
                Group {
                    if isStacked { stacked(line) } else { row(line) }
                }
                .padding(.vertical, Spacing.sm + 2)
                .overlay(alignment: .top) { Rectangle().fill(DSColor.separator).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
        }
        .background(alignment: .trailing) {
            if !isStacked {
                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(DSColor.accentFill.opacity(0.14)).frame(width: column)
                    .padding(.vertical, -Spacing.sm)
            }
        }
        .padding(.vertical, Spacing.sm)
        .accessibilityIdentifier("paywall-benefits")
    }

    private func row(_ line: Line) -> some View {
        HStack(spacing: 0) {
            Text(line.title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.sm)
            cell(line.free, isPro: false).frame(width: column)
            cell(line.pro, isPro: true).frame(width: column)
        }
    }

    private func stacked(_ line: Line) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(line.title).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.sm) {
                Text("paywall.compare.free").foregroundStyle(DSColor.textSecondary)
                cell(line.free, isPro: false)
            }
            HStack(spacing: Spacing.sm) {
                Text(verbatim: "Pro").foregroundStyle(DSColor.accent)
                cell(line.pro, isPro: true)
            }
        }
        .font(DSFont.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func cell(_ value: Value, isPro: Bool) -> some View {
        Group {
            switch value {
            case .yes:
                Image(systemName: "checkmark").font(DSFont.subheadline.weight(.bold)).foregroundStyle(isPro ? DSColor.accent : DSColor.textSecondary)
                    .accessibilityLabel(isPro ? "paywall.compare.a11y.pro" : "paywall.compare.a11y.free")
            case .no:
                Image(systemName: "minus").font(DSFont.subheadline).foregroundStyle(DSColor.textTertiary).accessibilityLabel("paywall.compare.a11y.none")
            case .count(let count):
                Text(verbatim: "\(count)").font(DSFont.numericMedium).foregroundStyle(isPro ? DSColor.accent : DSColor.textSecondary)
            }
        }
    }
}

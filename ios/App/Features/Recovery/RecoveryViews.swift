import DataKit
import DesignSystem
import SwiftUI

/// "Tomorrow 14:00" for Pro; without it a lock that says there is a time, and opens the offer.
struct ReadyTime: View {
    /// Nil where one lock stands for a whole list of times.
    let date: Date?
    let now: Date
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var showsPaywall = false

    var body: some View {
        if FeatureGate.isLocked(.recoveryTimes, isPro: container.purchases.isPro) {
            Button {
                Haptics.play(.light)
                showsPaywall = true
            } label: {
                // Not a `Label`: a list would set its icon in a column of its own.
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "lock.fill").accessibilityHidden(true)
                    Text("recovery.time.locked")
                }
                .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .frame(minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The touch area is taller than the words; the line around it stays as high as they are.
            .padding(.vertical, -Spacing.sm)
            .accessibilityHint(Text("paywall.seePro.hint"))
            .accessibilityIdentifier("recovery-time-locked")
            .sheet(isPresented: $showsPaywall) { PaywallSheet(feature: .recoveryTimes) }
        } else if let date {
            Text(verbatim: RecoveryFormat.ready(at: date, now: now, locale: locale))
                .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .contentTransition(.numericText())
                .accessibilityIdentifier("recovery-time")
        }
    }
}

/// The Muscles page seen as rest: the muscles that still recover with what is left, and the ready ones with how long they have waited.
struct RecoverySection: View {
    let report: RecoveryReport
    let now: Date
    @Environment(\.locale) private var locale

    var body: some View {
        let resting = report.resting(at: now).compactMap(Muscle.init(rawValue:))
        VStack(alignment: .leading, spacing: Spacing.md) {
            if !report.hasTraining {
                DashedNotice(message: "recovery.empty").accessibilityIdentifier("recovery-empty")
            } else {
                if !resting.isEmpty {
                    WorkoutSectionTitle("recovery.resting.title") { ReadyTime(date: nil, now: now) }
                    ProfileGroup {
                        ForEach(resting, id: \.self) { muscle in
                            if muscle != resting.first { ProfileDivider(inset: Spacing.md) }
                            if let recovery = report.muscles[muscle.rawValue] { RecoveryRow(muscle: muscle, recovery: recovery, now: now) }
                        }
                    }
                }
                ready
            }
            Text("recovery.note").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .screenIdentifier("recovery-section")
    }

    /// What could be trained now, the muscle that has waited longest first; those without a workout lately share the last line.
    @ViewBuilder private var ready: some View {
        let rested = report.rested(at: now).compactMap(Muscle.init(rawValue:))
        let idle = Muscle.allCases.filter { report.muscles[$0.rawValue] == nil }
        if !rested.isEmpty || !idle.isEmpty {
            WorkoutSectionTitle("recovery.ready.title") {
                Text("recovery.ready.last").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            ProfileGroup {
                ForEach(rested, id: \.self) { muscle in
                    if muscle != rested.first { ProfileDivider(inset: Spacing.md) }
                    if let recovery = report.muscles[muscle.rawValue] { ReadyRow(muscle: muscle, trainedAt: recovery.trainedAt, now: now) }
                }
                if !idle.isEmpty {
                    if !rested.isEmpty { ProfileDivider(inset: Spacing.md) }
                    AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        // All seventeen names in a row say less than two words.
                        Text(verbatim: rested.isEmpty && idle.count == Muscle.allCases.count
                            ? LocalizedText.string("recovery.ready.all", locale: locale) : idle.phrase(locale: locale))
                            .foregroundStyle(DSColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("recovery.ready.idle \(Int(RecoveryModel.window / 86_400))").foregroundStyle(DSColor.textSecondary)
                    }
                    .font(DSFont.subheadline)
                    .padding(Spacing.md)
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("recovery-ready")
        }
    }
}

/// One muscle that is ready: its name and when it last had a workout. It opens the muscle's page.
private struct ReadyRow: View {
    let muscle: Muscle
    let trainedAt: Date
    let now: Date
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: AnalysisRoute.muscle(muscle.rawValue)) {
            HStack(spacing: Spacing.sm + 4) {
                if !typeSize.isAccessibilitySize { MusclePicture(muscle) }
                Text(verbatim: muscle.localizedName(locale: locale)).font(DSFont.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: RecoveryFormat.daysAgo(trainedAt, now: now, locale: locale))
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                ProfileChevron()
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recovery-ready-\(muscle.rawValue)")
    }
}

/// One muscle that still rests: its name, how far it is, and when it is ready. The name opens the muscle's page.
private struct RecoveryRow: View {
    let muscle: Muscle
    let recovery: MuscleRecovery
    let now: Date
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.sm + 4) {
            NavigationLink(value: AnalysisRoute.muscle(muscle.rawValue)) {
                HStack(spacing: Spacing.sm + 4) {
                    if !typeSize.isAccessibilitySize { MusclePicture(muscle) }
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text(verbatim: muscle.localizedName(locale: locale)).font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.textPrimary)
                        // Never drawn full while it still rests: 99 % looked done.
                        MeterBar(fraction: min(recovery.share(at: now), 0.96), height: 4).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(recovery.state(at: now).titleKey))
            .accessibilityIdentifier("recovery-row-\(muscle.rawValue)")
            // Without Pro one lock in the title stands for all of them.
            if !FeatureGate.isLocked(.recoveryTimes, isPro: container.purchases.isPro) { ReadyTime(date: recovery.readyAt, now: now) }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
    }
}

/// On a program day: which of its muscles still recover. Silent about a day that can simply be trained.
struct DayRecoveryNote: View {
    let recovery: DayRecovery
    let now: Date
    /// Opens the day whose muscles are ready.
    var onAlternative: ((DayRecovery.Alternative) -> Void)?
    var onOpen: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        if !recovery.tired.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                if let onOpen {
                    Button {
                        Haptics.play(.light)
                        onOpen()
                    } label: { line(opens: true) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("day-recovery-open")
                } else {
                    line(opens: false)
                }
                if let readyAt = recovery.readyAt { ReadyTime(date: readyAt, now: now).padding(.leading, Self.iconColumn) }
                if let alternative = recovery.alternative, let onAlternative {
                    Button {
                        Haptics.play(.light)
                        onAlternative(alternative)
                    } label: {
                        Text("recovery.day.instead \(alternative.name)").lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .buttonStyle(.dsGlass(.clear))
                    .accessibilityIdentifier("day-recovery-alternative")
                }
            }
            .padding(Spacing.md)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("day-recovery")
        }
    }

    private static let iconColumn: CGFloat = 24 + Spacing.sm

    private func line(opens: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: "moon.zzz.fill")
                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text("recovery.day.tired \(Array(recovery.tired.prefix(3)).phrase(locale: locale))")
                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.sm)
            if opens {
                Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: opens ? HitTarget.minimum : nil)
        .contentShape(Rectangle())
    }
}

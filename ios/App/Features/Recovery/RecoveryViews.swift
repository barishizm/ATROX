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

/// The Muscles page seen as rest: how many muscles are ready, the figure with the tired ones lit, and each of them with what is left.
struct RecoverySection: View {
    let report: RecoveryReport
    let now: Date
    @Environment(\.locale) private var locale

    var body: some View {
        let resting = report.resting(at: now).compactMap(Muscle.init(rawValue:))
        let ready = Muscle.allCases.filter { !resting.contains($0) }
        VStack(alignment: .leading, spacing: Spacing.md) {
            if !report.hasTraining {
                DashedNotice(message: "recovery.empty").accessibilityIdentifier("recovery-empty")
            } else {
                if !resting.isEmpty {
                    WorkoutSectionTitle("recovery.resting.title") { ReadyTime(date: nil, now: now) }
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(resting, id: \.self) { muscle in
                                if muscle != resting.first { Divider().overlay(DSColor.separator).padding(.leading, Spacing.md) }
                                if let recovery = report.muscles[muscle.rawValue] { RecoveryRow(muscle: muscle, recovery: recovery, now: now) }
                            }
                        }
                    }
                }
                if !ready.isEmpty {
                    WorkoutSectionTitle("recovery.ready.title")
                    Card {
                        // All seventeen names in a row say less than two words.
                        Text(verbatim: resting.isEmpty ? LocalizedText.string("recovery.ready.all", locale: locale) : ready.phrase(locale: locale))
                            .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("recovery-ready")
                }
            }
            Text("recovery.note").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .screenIdentifier("recovery-section")
    }
}

/// One muscle that still rests: its name, how far it is, and when it is ready. The name opens the muscle's page.
private struct RecoveryRow: View {
    let muscle: Muscle
    let recovery: MuscleRecovery
    let now: Date
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                NavigationLink(value: AnalysisRoute.muscle(muscle.rawValue)) {
                    Text(verbatim: muscle.localizedName(locale: locale)).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(Text(recovery.state(at: now).titleKey))
                .accessibilityIdentifier("recovery-row-\(muscle.rawValue)")
                // Without Pro one lock in the title stands for all of them.
                if !FeatureGate.isLocked(.recoveryTimes, isPro: container.purchases.isPro) { ReadyTime(date: recovery.readyAt, now: now) }
            }
            // Never drawn full while it still rests: 99 % looked done.
            MeterBar(fraction: min(recovery.share(at: now), 0.96), height: 4).accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.md)
    }
}

/// On a program day: whether its muscles are ready. Silent about a day that can simply be trained unless `saysReady`.
struct DayRecoveryNote: View {
    let recovery: DayRecovery
    let now: Date
    var saysReady = false
    /// Opens the day whose muscles are ready.
    var onAlternative: ((DayRecovery.Alternative) -> Void)?
    var onOpen: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        if !recovery.tired.isEmpty || saysReady {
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
                if !recovery.tired.isEmpty, let readyAt = recovery.readyAt { ReadyTime(date: readyAt, now: now).padding(.leading, Self.iconColumn) }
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
            Image(systemName: recovery.tired.isEmpty ? "checkmark" : "moon.zzz.fill")
                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            Group {
                if recovery.tired.isEmpty {
                    Text("recovery.day.ready")
                } else {
                    Text("recovery.day.tired \(Array(recovery.tired.prefix(3)).phrase(locale: locale))")
                }
            }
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

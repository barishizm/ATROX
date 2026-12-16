import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

enum ProfileSection: CaseIterable, Hashable {
    case activity, programs, records, bodyWeight

    var title: LocalizedStringKey {
        switch self {
        case .activity: "social.section.activity"
        case .programs: "social.section.programs"
        case .records: "social.section.records"
        case .bodyWeight: "social.section.bodyweight"
        }
    }

    func access(in view: SocialProfileView) -> SectionAccess {
        switch self {
        case .activity: view.activityAccess
        case .programs: view.programsAccess
        case .records: view.recordsAccess
        case .bodyWeight: view.bodyWeightAccess
        }
    }

    func level(in profile: SocialProfile) -> SharingLevel {
        switch self {
        case .activity: profile.activity
        case .programs: profile.programs
        case .records: profile.records
        case .bodyWeight: profile.bodyWeight
        }
    }
}

/// The body of a profile, mine or someone else's: the week at a glance, then each section the viewer may see.
/// A section the owner shares with followers only shows a lock to everyone else; one nobody may see is not drawn.
struct ProfileSections: View {
    let view: SocialProfileView
    let unit: WeightUnit
    /// Set on my own profile: each section then names who can see it and links to the sharing settings.
    var ownProfile: SocialProfile?
    /// Off on my own profile, whose page already shows the same figures from the device.
    var showsStats = true

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            // Workout counts are activity: the server sends them as 0 unless the viewer may see activity (schema_36),
            // so they are drawn only then. With no counts and no shared score there is nothing to show.
            if showsStats, let stats = view.stats, view.activityAccess == .visible || stats.score != nil {
                StatsStrip(stats: stats, showsCounts: view.activityAccess == .visible)
            }
            ForEach(ProfileSection.allCases, id: \.self) { section in
                let access = section.access(in: view)
                if access != .hidden || ownProfile != nil {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        header(section, access: access)
                        switch access {
                        case .visible: content(section)
                        case .locked: LockedRow()
                        case .hidden: EmptyView()
                        }
                    }
                }
            }
        }
    }

    private func header(_ section: ProfileSection, access: SectionAccess) -> some View {
        HStack(alignment: .center) {
            Text(section.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if let ownProfile {
                NavigationLink(value: ProfileRoute.sharing) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: Self.symbol(section.level(in: ownProfile), isPrivate: ownProfile.isPrivate))
                        Text(Self.audience(section.level(in: ownProfile), isPrivate: ownProfile.isPrivate))
                    }
                    .font(DSFont.caption.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    .padding(.horizontal, Spacing.sm)
                    .frame(minHeight: 28)
                    .glassEffect(Glass.regular.tint(dsGlassDim).interactive(), in: Capsule())
                    .frame(minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-audience-\(section)")
            }
        }
    }

    private static func symbol(_ level: SharingLevel, isPrivate: Bool) -> String {
        switch level {
        case .off: "eye.slash"
        case .followers: "person.2"
        case .everyone: isPrivate ? "person.2" : "globe"
        }
    }

    private static func audience(_ level: SharingLevel, isPrivate: Bool) -> LocalizedStringKey {
        switch level {
        case .off: "social.audience.off"
        case .followers: "social.audience.followers"
        case .everyone: isPrivate ? "social.audience.followers" : "social.audience.everyone"
        }
    }

    @ViewBuilder private func content(_ section: ProfileSection) -> some View {
        switch section {
        case .activity:
            if view.activity.isEmpty { EmptySection() } else { ActivityList(workouts: view.activity, unit: unit) }
        case .programs:
            if view.programs.isEmpty { EmptySection() } else { ProgramList(programs: view.programs) }
        case .records:
            if view.records.isEmpty { EmptySection() } else { RecordList(records: view.records, unit: unit) }
        case .bodyWeight:
            if let weight = view.bodyWeight, weight.latestKg != nil {
                BodyWeightBlock(weight: weight, unit: unit, isMe: ownProfile != nil)
            } else { EmptySection() }
        }
    }
}

/// A single grouped surface: rows separated by hairlines, no cards inside.
private struct GroupedRows<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

private struct EmptySection: View {
    var body: some View {
        Text("social.section.empty").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.md)
            .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

private struct LockedRow: View {
    var body: some View {
        Label("social.section.locked", systemImage: "lock.fill")
            .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.md)
            .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityIdentifier("section-locked")
    }
}

private struct StatsStrip: View {
    let stats: SharedStats
    var showsCounts = true
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            if showsCounts {
                cell("social.stat.week", value: "\(stats.weeklyWorkouts)")
                if stats.workoutsTotal > 0 {
                    Rectangle().fill(DSColor.separator).frame(width: 0.5, height: 32)
                    cell("social.stat.total", value: stats.workoutsTotal.formatted(.number.locale(locale)))
                }
            }
            if let score = stats.score {
                if showsCounts { Rectangle().fill(DSColor.separator).frame(width: 0.5, height: 32) }
                cell("social.stat.score", value: "\(score)", footnote: ScoreLevel(score: Double(score)).localizedName(locale: locale))
            }
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity)
        .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-stats")
    }

    private func cell(_ title: LocalizedStringKey, value: String, footnote: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
            Text(title).font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
            if let footnote { Text(verbatim: footnote).font(Font.caption2).foregroundStyle(DSColor.textTertiary) }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ActivityList: View {
    let workouts: [SharedWorkout]
    let unit: WeightUnit
    @Environment(\.locale) private var locale

    var body: some View {
        GroupedRows {
            ForEach(Array(workouts.enumerated()), id: \.element.id) { index, workout in
                if index > 0 { Rectangle().fill(DSColor.separator).frame(height: 0.5).padding(.leading, Spacing.md) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(workout.name.isEmpty ? String(localized: "social.activity.untitled", locale: locale) : workout.name)
                            .font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                        Spacer(minLength: Spacing.sm)
                        Text(workout.startedAt, format: .dateTime.day().month(.abbreviated).locale(locale))
                            .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                    Text("social.activity.summary \(workout.exerciseCount) \(workout.setCount) \(Self.volume(workout.volumeKg, unit: unit, locale: locale))")
                        .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                .accessibilityElement(children: .combine)
            }
        }
    }

    static func volume(_ kg: Int, unit: WeightUnit, locale: Locale) -> String {
        let value = unit.value(fromKilograms: Double(kg))
        return value.formatted(.number.precision(.fractionLength(0)).locale(locale)) + " " + unit.symbol
    }
}

private struct ProgramList: View {
    let programs: [SharedProgram]

    var body: some View {
        GroupedRows {
            ForEach(Array(programs.enumerated()), id: \.element.id) { index, program in
                if index > 0 { Rectangle().fill(DSColor.separator).frame(height: 0.5).padding(.leading, Spacing.md) }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        ForEach(program.days) { day in
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                Text(verbatim: day.name).font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                                ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, exercise in
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(verbatim: exercise.name).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                                        Spacer(minLength: Spacing.sm)
                                        Text(verbatim: Self.target(exercise)).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, Spacing.sm)
                } label: {
                    HStack {
                        Text(verbatim: program.name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                        Spacer(minLength: Spacing.sm)
                        Text("social.program.days \(program.days.count)").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                    .frame(minHeight: HitTarget.minimum)
                }
                .tint(DSColor.textSecondary)
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
            }
        }
    }

    /// "4 × 6–10", "3 × 8" or just "3 sets" when no reps are set.
    static func target(_ exercise: SharedProgramExercise) -> String {
        switch (exercise.repsMin, exercise.repsMax) {
        case let (min?, max?) where min != max: "\(exercise.sets) × \(min)–\(max)"
        case let (min?, _): "\(exercise.sets) × \(min)"
        case let (_, max?): "\(exercise.sets) × \(max)"
        default: "\(exercise.sets) ×"
        }
    }
}

private struct RecordList: View {
    let records: [SharedRecord]
    let unit: WeightUnit
    @Environment(\.locale) private var locale

    var body: some View {
        GroupedRows {
            ForEach(Array(records.enumerated()), id: \.offset) { index, record in
                if index > 0 { Rectangle().fill(DSColor.separator).frame(height: 0.5).padding(.leading, Spacing.md) }
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: record.exercise).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                        HStack(spacing: Spacing.xs) {
                            Text(record.kind == .e1rm ? "social.record.e1rm" : "social.record.weight")
                            Text(verbatim: "·")
                            Text(record.date, format: .dateTime.day().month(.abbreviated).year().locale(locale))
                        }
                        .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: unit.value(fromKilograms: record.valueKg)
                        .formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " " + unit.symbol)
                        .font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                }
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct BodyWeightBlock: View {
    let weight: SharedBodyWeight
    let unit: WeightUnit
    let isMe: Bool
    @Environment(\.locale) private var locale

    private var points: [WeightPoint] {
        weight.series.map { WeightPoint(id: UUID(), date: $0.date, kilograms: $0.kg) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                if let kg = weight.latestKg {
                    Text(verbatim: unit.value(fromKilograms: kg).formatted(.number.precision(.fractionLength(0...1)).locale(locale)))
                        .font(DSFont.display).foregroundStyle(DSColor.textPrimary)
                    Text(verbatim: unit.symbol).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                }
                Spacer()
                if let change {
                    Text(verbatim: unit.value(fromKilograms: change)
                        .formatted(.number.sign(strategy: .always()).precision(.fractionLength(0...1)).locale(locale)) + " " + unit.symbol)
                        .font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary)
                }
            }
            if points.count > 2 { WeightChart(points: points, unit: unit, height: 120) }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    /// Change across the shared window (oldest to newest point).
    private var change: Double? {
        guard let first = weight.series.first, let last = weight.series.last, weight.series.count > 1 else { return nil }
        return last.kg - first.kg
    }
}

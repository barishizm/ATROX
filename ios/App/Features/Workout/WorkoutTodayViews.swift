import DataKit
import DesignSystem
import SwiftUI

/// The seven days of this week. Today wears a ring, the picked day the white thumb; a dot marks a planned day
/// (blue) or a trained one (apricot). One tap shows that day below.
struct WeekStrip: View {
    let week: WorkoutWeek
    let selected: Int?
    let onSelect: (WorkoutWeek.Day) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: 0) {
                ForEach(week.days) { day in cell(day).frame(maxWidth: .infinity) }
            }
            progress
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-week")
    }

    private func cell(_ day: WorkoutWeek.Day) -> some View {
        let isSelected = day.weekday == selected
        return Button { onSelect(day) } label: {
            VStack(spacing: Spacing.xs) {
                Text(verbatim: day.date.formatted(.dateTime.weekday(.narrow).locale(locale)))
                    .font(DSFont.caption.weight(.semibold))
                    .foregroundStyle(day.isToday ? DSColor.textPrimary : DSColor.textSecondary)
                Text(verbatim: day.date.formatted(.dateTime.day().locale(locale)))
                    .font(DSFont.numericSmall)
                    .foregroundStyle(isSelected ? DSColor.background : (day.planned == nil ? DSColor.textSecondary : DSColor.textPrimary))
                    .frame(width: 38, height: 38)
                    .background {
                        if isSelected {
                            Circle().fill(DSColor.textPrimary)
                        } else if day.isToday {
                            Circle().strokeBorder(DSColor.textPrimary.opacity(0.7), lineWidth: 1.5)
                        }
                    }
                Circle().fill(dotColor(day)).frame(width: 5, height: 5)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label(day)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("workout-week-\(day.weekday)")
    }

    private func dotColor(_ day: WorkoutWeek.Day) -> Color {
        if day.trained { return DSColor.highlight }
        return day.planned == nil ? .clear : DSColor.accent
    }

    private func label(_ day: WorkoutWeek.Day) -> String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))]
        if let planned = day.planned { parts.append(planned.name) }
        if day.trained { parts.append(String(localized: "workout.week.trained", locale: locale)) }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var progress: some View {
        Group {
            if week.plannedCount > 0 {
                Text("workout.week.progress \(week.trainedCount) \(week.plannedCount)")
            } else {
                Text("workout.week.count \(week.trainedCount)")
            }
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        .padding(.horizontal, Spacing.xs)
        .accessibilityIdentifier("workout-week-progress")
    }
}

/// The day the strip points at: its name, how long it is, every exercise with its target, and one button to start.
/// Tapping the name opens the day to edit it.
struct DayCard: View {
    let routine: RoutineSnapshot
    let day: RoutineDaySnapshot
    let isToday: Bool
    let date: Date
    let names: [String: String]
    let hasActiveWorkout: Bool
    /// A workout was logged on this day already.
    var isDone = false
    let onStart: () -> Void
    let onContinue: () -> Void
    @Environment(\.locale) private var locale

    private static let previewLimit = 6

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                NavigationLink(value: WorkoutRoute.routineDay(routineId: routine.id, dayId: day.id)) { heading }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("today-open-day")
                figures
                if !day.exercises.isEmpty { exerciseList }
                action
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-day-card")
    }

    private var title: String { RoutineDayView.title(of: day, routine: routine) }

    private var heading: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: day.name.isEmpty ? title : day.name)
                    .font(DSFont.display).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: Spacing.xxs) {
                    if isDone {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.highlight)
                            .accessibilityHidden(true)
                        Text("workout.day.done").foregroundStyle(DSColor.textPrimary)
                        Text(verbatim: "·").foregroundStyle(DSColor.textTertiary)
                    }
                    Text(verbatim: subtitle).foregroundStyle(DSColor.textSecondary)
                }
                .font(DSFont.footnote)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    /// "Today · Push / Pull / Legs" or "Friday".
    private var subtitle: String {
        let when = isToday
            ? String(localized: "workout.tab.today", locale: locale)
            : date.formatted(.dateTime.weekday(.wide).locale(locale))
        return routine.days.count > 1 ? "\(when) · \(routine.name)" : when
    }

    private var figures: some View {
        let sets = day.exercises.reduce(0) { $0 + $1.input.targetSets }
        return HStack(alignment: .top, spacing: Spacing.xl) {
            WorkoutFigure(value: "\(day.exercises.count)", label: "workout.figure.exercises")
            WorkoutFigure(value: "\(sets)", label: "workout.figure.sets")
            WorkoutFigure(value: "\(RoutineDayView.estimatedMinutes(day))", label: "workout.figure.minutes")
        }
    }

    private var exerciseList: some View {
        let shown = day.exercises.prefix(Self.previewLimit)
        let hidden = day.exercises.count - shown.count
        return VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, exercise in
                Divider().overlay(DSColor.separator)
                HStack(spacing: Spacing.sm) {
                    Text(verbatim: names[HistoryContext.id(of: exercise.ref)] ?? "—")
                        .font(DSFont.callout).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: RoutineDayView.setsAndReps(exercise.input))
                        .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary).lineLimit(1)
                }
                .padding(.vertical, Spacing.sm + 2)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("today-exercise-\(index)")
            }
            if hidden > 0 {
                Divider().overlay(DSColor.separator)
                NavigationLink(value: WorkoutRoute.routineDay(routineId: routine.id, dayId: day.id)) {
                    Text("workout.day.more \(hidden)")
                        .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.accent)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var action: some View {
        if hasActiveWorkout {
            WorkoutActionButton("workout.continue", systemImage: "play.fill", action: onContinue)
                .accessibilityIdentifier("continue-workout")
        } else if isDone {
            WorkoutQuietButton(title: "workout.start.again", systemImage: "arrow.counterclockwise", action: onStart)
                .disabled(day.exercises.isEmpty)
                .accessibilityIdentifier("today-start")
        } else {
            WorkoutActionButton("workout.start.now", systemImage: "play.fill", action: onStart)
                .disabled(day.exercises.isEmpty)
                .opacity(day.exercises.isEmpty ? 0.45 : 1)
                .accessibilityIdentifier("today-start")
        }
    }
}

/// A strip day without a planned session: says so, and offers the next planned day or a one-off workout.
struct RestDayCard: View {
    let date: Date
    let next: WorkoutWeek.Day?
    let hasActiveWorkout: Bool
    let onNext: (WorkoutWeek.Day) -> Void
    let onStartEmpty: () -> Void
    let onContinue: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("workout.rest.day").font(DSFont.display).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("workout.rest.message \(date.formatted(.dateTime.weekday(.wide).locale(locale)))")
                        .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if hasActiveWorkout {
                    WorkoutActionButton("workout.continue", systemImage: "play.fill", action: onContinue)
                        .accessibilityIdentifier("continue-workout")
                } else {
                    if let next, let planned = next.planned {
                        let weekday = next.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
                        WorkoutActionButton(verbatim: Text("workout.rest.next \(planned.name) \(weekday)"), systemImage: "arrow.right") {
                            onNext(next)
                        }
                        .accessibilityIdentifier("today-next-day")
                    }
                    WorkoutQuietButton(title: "workout.start.empty", systemImage: "bolt.fill", action: onStartEmpty)
                        .accessibilityIdentifier("today-start-empty")
                }
            }
        }
        .accessibilityIdentifier("today-rest-card")
    }
}

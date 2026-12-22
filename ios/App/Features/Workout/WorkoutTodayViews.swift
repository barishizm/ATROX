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
        if day.trained { parts.append(LocalizedText.text("workout.week.trained", locale: locale)) }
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

/// The day the strip points at, set straight on the page: its name as the screen's one large element, how long it is,
/// every exercise with its sets and the weight to load next, and one button to start.
/// Tapping the name opens the day to edit it.
struct DayCard: View {
    let routine: RoutineSnapshot
    let day: RoutineDaySnapshot
    let isToday: Bool
    let date: Date
    let names: [String: String]
    /// Next target per exercise row ("62,5 kg × 8"); rows without history are absent.
    var targets: [UUID: String] = [:]
    /// A workout was logged on this day already.
    var isDone = false
    /// Not on the weekly plan for this date: simply the one whose turn it is.
    var isUpNext = false
    /// Opens the day's page, where an exercise is picked and its sets are logged.
    let onStart: () -> Void
    @Environment(\.locale) private var locale

    private static let previewLimit = 6

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                NavigationLink(value: WorkoutRoute.routineDay(routineId: routine.id, dayId: day.id)) { heading }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("today-open-day")
                figures
            }
            // Above the list: a five-exercise day pushes everything below it under the tab bar.
            action
            if !day.exercises.isEmpty { exerciseList }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-day-card")
    }

    private var title: String { RoutineDayView.title(of: day, routine: routine) }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: day.name.isEmpty ? title : day.name)
                    .dsHero().foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .multilineTextAlignment(.leading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Spacing.xs) {
                if isDone {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.highlight)
                        .accessibilityHidden(true)
                    Text("workout.day.done").foregroundStyle(DSColor.textPrimary)
                    Text(verbatim: "·").foregroundStyle(DSColor.textTertiary)
                }
                Text(verbatim: subtitle).foregroundStyle(DSColor.textSecondary)
            }
            .font(DSFont.callout)
        }
        .contentShape(Rectangle())
    }

    /// "Today · Push / Pull / Legs" or "Friday".
    private var subtitle: String {
        let when = isUpNext ? LocalizedText.text("workout.day.next", locale: locale) : isToday
            ? LocalizedText.text("workout.tab.today", locale: locale)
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
            if !targets.isEmpty {
                Text("workout.target.next").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.bottom, Spacing.xs)
                    .accessibilityHidden(true)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, exercise in
                Divider().overlay(DSColor.separator)
                row(exercise)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("today-exercise-\(index)")
            }
            Divider().overlay(DSColor.separator)
            if hidden > 0 {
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

    private func row(_ exercise: RoutineExerciseSnapshot) -> some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: names[HistoryContext.id(of: exercise.ref)] ?? "—")
                    .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                Text(verbatim: RoutineDayView.setsAndReps(exercise.input))
                    .font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let target = targets[exercise.id] {
                Text(verbatim: target).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).fixedSize()
                    .accessibilityLabel(Text("workout.target.value \(target)"))
            }
        }
        .padding(.vertical, Spacing.sm + 2)
    }

    @ViewBuilder
    private var action: some View {
        if isDone {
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

/// A strip day without a planned session: says so, and offers the next planned day.
struct RestDayCard: View {
    let date: Date
    let next: WorkoutWeek.Day?
    let onNext: (WorkoutWeek.Day) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: 0) {
                Text("workout.rest.day").dsHero().foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("workout.rest.message \(date.formatted(.dateTime.weekday(.wide).locale(locale)))")
                    .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let next, let planned = next.planned {
                let weekday = next.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
                WorkoutActionButton(verbatim: Text("workout.rest.next \(planned.name) \(weekday)"), systemImage: "arrow.right") {
                    onNext(next)
                }
                .accessibilityIdentifier("today-next-day")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-rest-card")
    }
}

/// Programs exist but no weekday is planned and none is active: every program day is one tap away instead of a
/// dead end. The active program's days would come first, but then `DayCard` already shows the next one.
struct DayPickerList: View {
    struct Entry: Identifiable {
        let routine: RoutineSnapshot
        let day: RoutineDaySnapshot
        var id: UUID { day.id }
    }

    let entries: [Entry]
    @Environment(\.locale) private var locale

    /// Under the day whose turn it is: the others, with a plain title.
    private let isAddition: Bool

    init(routines: [RoutineSnapshot], except shown: UUID? = nil) {
        isAddition = shown != nil
        entries = routines.flatMap { routine in routine.days.map { Entry(routine: routine, day: $0) } }
            .filter { !$0.day.exercises.isEmpty && $0.day.id != shown }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if isAddition {
                if !entries.isEmpty { WorkoutSectionTitle("workout.pick.other") }
            } else { VStack(alignment: .leading, spacing: 0) {
                Text("workout.pick.title").dsHero().foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("workout.pick.message").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } }
            VStack(spacing: 0) {
                ForEach(entries) { entry in
                    Divider().overlay(DSColor.separator)
                    NavigationLink(value: WorkoutRoute.routineDay(routineId: entry.routine.id, dayId: entry.day.id)) { label(entry) }
                        .buttonStyle(RowPressStyle())
                        .accessibilityIdentifier("today-pick-day")
                }
                if !entries.isEmpty { Divider().overlay(DSColor.separator) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-day-picker")
    }

    private func label(_ entry: Entry) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: entry.day.name.isEmpty ? entry.routine.name : entry.day.name)
                    .font(DSFont.title).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                Text(verbatim: RoutineDayView.summary(entry.day, locale: locale))
                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.sm + 4)
        .contentShape(Rectangle())
    }
}

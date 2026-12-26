import DataKit
import DesignSystem
import SwiftUI

/// The seven days of this week as seven tall pills. The picked day is white, a trained one brass with a tick, a planned one
/// carries a dot in the action colour. One tap shows that day in the picture above.
struct WeekStrip: View {
    let week: WorkoutWeek
    let selected: Int?
    let onSelect: (WorkoutWeek.Day) -> Void
    @Environment(\.locale) private var locale
    @Namespace private var thumb

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            HStack(spacing: Spacing.sm - 2) {
                ForEach(week.days) { day in cell(day) }
            }
            progress
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workout-week")
    }

    private func cell(_ day: WorkoutWeek.Day) -> some View {
        let isSelected = day.weekday == selected
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Button { onSelect(day) } label: {
            VStack(spacing: Spacing.xs) {
                Text(verbatim: day.date.formatted(.dateTime.weekday(.narrow).locale(locale)))
                    .font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(isSelected ? DSColor.background.opacity(0.65) : DSColor.textSecondary)
                Text(verbatim: day.date.formatted(.dateTime.day().locale(locale)))
                    .font(DSFont.numericMedium)
                    .foregroundStyle(isSelected ? DSColor.background : (day.planned == nil && !day.isToday ? DSColor.textSecondary : DSColor.textPrimary))
                // The label says it; the check mark's own trait would call every trained day "selected".
                mark(day, isSelected: isSelected).frame(height: 14).accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.sm + 2)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .background {
                if isSelected { shape.fill(DSColor.textPrimary).matchedGeometryEffect(id: "thumb", in: thumb) }
            }
            .background { if !isSelected { Color.clear.dsSurface(shape) } }
            .overlay { if day.isToday, !isSelected { shape.strokeBorder(DSColor.textPrimary.opacity(0.6), lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(verbatim: label(day)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("workout-week-\(day.weekday)")
    }

    @ViewBuilder
    private func mark(_ day: WorkoutWeek.Day, isSelected: Bool) -> some View {
        if day.trained {
            Image(systemName: "checkmark.circle.fill").font(DSFont.icon(.small, weight: .bold))
                .foregroundStyle(DSColor.onHighlight, DSColor.highlightFill)
        } else {
            Circle().fill(day.planned == nil ? .clear : (isSelected ? DSColor.background : DSColor.accent)).frame(width: 6, height: 6)
        }
    }

    private func label(_ day: WorkoutWeek.Day) -> String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))]
        if let planned = day.planned { parts.append(planned.name) }
        if day.trained { parts.append(LocalizedText.text("workout.week.trained", locale: locale)) }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var progress: some View {
        if week.plannedCount > 0 {
            Text("workout.week.progress \(week.trainedCount) \(week.plannedCount)")
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .accessibilityIdentifier("workout-week-progress")
        }
    }
}

/// After a week below the goal: a rest week was used and the streak goes on.
struct RestWeekNote: View {
    let weeks: Int

    var body: some View {
        Label {
            Text("streak.rest.used \(weeks)").foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "moon.fill").foregroundStyle(DSColor.highlight)
        }
        .font(DSFont.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout-rest-week")
    }
}

/// The words on the picture of the day the strip points at: its name as the screen's one large element, how long it is, and
/// one button to start. Tapping the name opens the day to edit it.
struct DayHeadline: View {
    let routine: RoutineSnapshot
    let day: RoutineDaySnapshot
    let isToday: Bool
    let date: Date
    /// A workout was logged on this day already.
    var isDone = false
    /// Not on the weekly plan for this date: simply the one whose turn it is.
    var isUpNext = false
    /// Opens the day's page, where an exercise is picked and its sets are logged.
    let onStart: () -> Void
    @Environment(\.locale) private var locale
    @Environment(ActiveWorkoutPresenter.self) private var presenter: ActiveWorkoutPresenter?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            NavigationLink(value: WorkoutRoute.routineDay(routineId: routine.id, dayId: day.id)) { heading }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today-open-day")
            DayFigures(day: day)
            action.padding(.top, Spacing.xs)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-day-card")
    }

    private var title: String { RoutineDayView.title(of: day, routine: routine) }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.xs + 2) {
                if isDone {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.highlight).accessibilityHidden(true)
                    Text("workout.day.done").foregroundStyle(DSColor.highlight)
                    Text(verbatim: "·").foregroundStyle(DSColor.textTertiary)
                }
                Text(verbatim: subtitle).foregroundStyle(DSColor.textSecondary)
            }
            .font(DSFont.subheadline.weight(.semibold))
            Text(verbatim: day.name.isEmpty ? title : day.name)
                .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .lineLimit(2).minimumScaleFactor(0.5)
                .multilineTextAlignment(.leading)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// "Today · Push / Pull / Legs" or "Friday".
    private var subtitle: String {
        let when = isUpNext ? LocalizedText.text("workout.day.next", locale: locale) : isToday
            ? LocalizedText.text("workout.tab.today", locale: locale)
            : date.formatted(.dateTime.weekday(.wide).locale(locale))
        return routine.days.count > 1 ? "\(when) · \(routine.name)" : when
    }

    @ViewBuilder
    private var action: some View {
        if let presenter, presenter.hasActiveWorkout {
            ResumeWorkoutButton(presenter: presenter)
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

/// One workout at a time: the large button leads back into it instead of offering another start.
private struct ResumeWorkoutButton: View {
    let presenter: ActiveWorkoutPresenter

    var body: some View {
        WorkoutActionButton("workout.resume", systemImage: "play.fill") { presenter.resume() }
            .accessibilityIdentifier("today-resume")
    }
}

/// "5 exercises | 18 sets | 64 min" as three large numbers.
struct DayFigures: View {
    let day: RoutineDaySnapshot
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let exercises = day.exercises.count
        let sets = day.exercises.reduce(0) { $0 + $1.input.targetSets }
        AdaptiveRow(alignment: .center, spacing: Spacing.lg) {
            WorkoutFigure(value: "\(exercises)", label: exercises == 1 ? "workout.figure.exercises.one" : "workout.figure.exercises")
            rule
            WorkoutFigure(value: "\(sets)", label: sets == 1 ? "workout.figure.sets.one" : "workout.figure.sets")
            rule
            WorkoutFigure(value: "\(RoutineDayView.estimatedMinutes(day))", label: "workout.figure.minutes")
        }
    }

    @ViewBuilder private var rule: some View {
        if !typeSize.isAccessibilitySize { Color.white.opacity(0.2).frame(width: 1, height: 32).accessibilityHidden(true) }
    }
}

/// What the day holds: each exercise with its picture, its sets and the weight to load next.
struct DayExercises: View {
    let routine: RoutineSnapshot
    let day: RoutineDaySnapshot
    let names: [String: String]
    let items: [String: ExerciseListItem]
    /// Next target per exercise row ("62,5 kg × 8"); rows without history are absent.
    var targets: [UUID: String] = [:]

    private static let previewLimit = 6
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shown = day.exercises.prefix(Self.previewLimit)
        let hidden = day.exercises.count - shown.count
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("routine.day.exercises.title") {
                if !targets.isEmpty {
                    Text("workout.target.next").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                }
            }
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, exercise in
                        if index > 0 { WorkoutHairline().padding(.leading, 60 + Spacing.sm + Spacing.md + 4) }
                        row(exercise)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("today-exercise-\(index)")
                    }
                    if hidden > 0 {
                        WorkoutHairline()
                        NavigationLink(value: WorkoutRoute.routineDay(routineId: routine.id, dayId: day.id)) {
                            Text("workout.day.more \(hidden)")
                                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPressStyle())
                    }
                }
            }
        }
    }

    private func row(_ exercise: RoutineExerciseSnapshot) -> some View {
        let id = HistoryContext.id(of: exercise.ref)
        // At the largest text the target goes under the name instead of squeezing it out.
        let isLarge = typeSize.isAccessibilitySize
        return HStack(spacing: Spacing.sm + 4) {
            ExerciseThumbnail(fileName: items[id]?.thumbnailName, size: 60)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: names[id] ?? "—")
                    .font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(isLarge ? nil : 2)
                Text(verbatim: RoutineDayView.setsAndReps(exercise.input))
                    .font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary).lineLimit(1)
                if isLarge { target(of: exercise) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isLarge { target(of: exercise) }
        }
        .padding(.leading, Spacing.sm + 4).padding(.trailing, Spacing.md)
        .padding(.vertical, Spacing.sm + 2)
    }

    @ViewBuilder private func target(of exercise: RoutineExerciseSnapshot) -> some View {
        if let target = targets[exercise.id] {
            Text(verbatim: target).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                .accessibilityLabel(Text("workout.target.value \(target)"))
        }
    }
}

/// The words on the picture of a day without a planned session: says so, and offers the next planned day.
struct RestDayHeadline: View {
    let date: Date
    let next: WorkoutWeek.Day?
    let onNext: (WorkoutWeek.Day) -> Void
    @Environment(\.locale) private var locale
    @Environment(ActiveWorkoutPresenter.self) private var presenter: ActiveWorkoutPresenter?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HeroWords(title: "workout.rest.day", message: "workout.rest.message \(date.formatted(.dateTime.weekday(.wide).locale(locale)))")
            if let presenter, presenter.hasActiveWorkout {
                ResumeWorkoutButton(presenter: presenter)
            } else if let next, let planned = next.planned {
                let weekday = next.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
                WorkoutActionButton(verbatim: Text("workout.rest.next \(planned.name) \(weekday)"), systemImage: "arrow.right") {
                    onNext(next)
                }
                .accessibilityIdentifier("today-next-day")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-rest-card")
    }
}

/// A large title and a sentence on a picture.
struct HeroWords: View {
    let title: LocalizedStringKey
    var message: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .lineLimit(3).minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            if let message { Text(message).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Program days as a row of pictures to swipe through: the others next to the day whose turn it is, or all of them when no
/// weekday is planned and no program is active, so that is never a dead end.
struct DayPickerList: View {
    struct Entry: Identifiable {
        let routine: RoutineSnapshot
        let day: RoutineDaySnapshot
        var id: UUID { day.id }
    }

    let entries: [Entry]
    let art: [UUID: TrainingArt]
    @Environment(\.locale) private var locale

    init(routines: [RoutineSnapshot], except shown: UUID? = nil, art: [UUID: TrainingArt] = [:]) {
        self.art = art
        entries = routines.flatMap { routine in routine.days.map { Entry(routine: routine, day: $0) } }
            .filter { !$0.day.exercises.isEmpty && $0.day.id != shown }
    }

    var body: some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                WorkoutSectionTitle("workout.pick.other").padding(.horizontal, Spacing.md)
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.sm + 4) {
                        ForEach(entries) { entry in
                            NavigationLink(value: WorkoutRoute.routineDay(routineId: entry.routine.id, dayId: entry.day.id)) {
                                PhotoCard(
                                    art: art[entry.day.id] ?? .full,
                                    title: entry.day.name.isEmpty ? entry.routine.name : entry.day.name,
                                    subtitle: RoutineDayView.summary(entry.day, locale: locale)
                                )
                                // A card of fixed size; the page of the day says it in full.
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .frame(width: 172, height: 216)
                            }
                            .buttonStyle(PressScaleStyle())
                            .zoomSource(WorkoutRoute.routineDay(routineId: entry.routine.id, dayId: entry.day.id), art: art[entry.day.id] ?? .full)
                            .carouselCard()
                            .accessibilityIdentifier("today-pick-day")
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.horizontal, Spacing.md, for: .scrollContent)
                .scrollClipDisabled()
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("today-day-picker")
        }
    }
}

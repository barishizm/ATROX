import DataKit
import DesignSystem
import SwiftUI

/// The seven days of this week as seven pills. The picked day is white, a trained one brass with a tick on its lower edge, a
/// planned one carries a dot. The marks sit where a pill has room anyway, so a day without one is no emptier than the others.
/// One tap shows that day above.
struct WeekStrip: View {
    let week: WorkoutWeek
    let selected: Int?
    let onSelect: (WorkoutWeek.Day) -> Void
    @Environment(\.locale) private var locale
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: Spacing.sm - 2) {
            ForEach(week.days) { day in cell(day) }
        }
        // The ticks reach below the pills.
        .padding(.bottom, week.trainedCount > 0 ? Spacing.xs : 0)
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
                    .font(DSFont.numericMedium).foregroundStyle(number(day, isSelected: isSelected))
            }
            .padding(.vertical, Spacing.sm + 4)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .background {
                if isSelected { shape.fill(DSColor.textPrimary).matchedGeometryEffect(id: "thumb", in: thumb) }
            }
            .background {
                if !isSelected {
                    Color.clear.dsSurface(shape).overlay { if day.trained { shape.fill(DSColor.highlightFill.opacity(0.18)) } }
                }
            }
            .overlay { if day.isToday, !isSelected { shape.strokeBorder(DSColor.textPrimary.opacity(0.6), lineWidth: 1.5) } }
            // The label says it; the check mark's own trait would call every trained day "selected".
            .overlay(alignment: .bottom) { mark(day, isSelected: isSelected).accessibilityHidden(true) }
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(verbatim: label(day)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("workout-week-\(day.weekday)")
    }

    private func number(_ day: WorkoutWeek.Day, isSelected: Bool) -> Color {
        if isSelected { return DSColor.background }
        if day.trained { return DSColor.highlight }
        return day.planned == nil && !day.isToday ? DSColor.textSecondary : DSColor.textPrimary
    }

    @ViewBuilder
    private func mark(_ day: WorkoutWeek.Day, isSelected: Bool) -> some View {
        if day.trained {
            Image(systemName: "checkmark.circle.fill").font(DSFont.icon(.small, weight: .bold))
                .foregroundStyle(DSColor.onHighlight, DSColor.highlightFill)
                .background(Circle().fill(DSColor.background).padding(-2))
                // Half over the edge.
                .offset(y: Spacing.sm)
        } else if day.planned != nil {
            Circle().fill(isSelected ? DSColor.background : DSColor.accent).frame(width: 5, height: 5).padding(.bottom, Spacing.xs + 1)
        }
    }

    private func label(_ day: WorkoutWeek.Day) -> String {
        var parts = [day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))]
        if let planned = day.planned { parts.append(planned.name) }
        if day.trained { parts.append(LocalizedText.text("workout.week.trained", locale: locale)) }
        return parts.joined(separator: ", ")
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

/// The day the strip points at, in the middle under the score: the workout's name, or that it is a rest day. Tapping the name
/// opens the day to edit it.
struct DayHeadline: View {
    /// Nil on a rest day.
    let planned: (routine: RoutineSnapshot, day: RoutineDaySnapshot)?
    @Environment(\.locale) private var locale

    var body: some View {
        if let planned {
            NavigationLink(value: WorkoutRoute.routineDay(routineId: planned.routine.id, dayId: planned.day.id)) {
                name(Text(verbatim: planned.day.name.isEmpty ? RoutineDayView.title(of: planned.day, routine: planned.routine) : planned.day.name))
            }
            .buttonStyle(.plain)
            .accessibilityValue(Text(verbatim: RoutineDayView.summary(planned.day, locale: locale)))
            .accessibilityIdentifier("today-open-day")
        } else {
            RestDayTitle()
        }
    }

    private func name(_ text: Text) -> some View {
        text.font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
            .lineLimit(2).minimumScaleFactor(0.5)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .accessibilityAddTraits(.isHeader)
    }
}

/// "REST DAY" in wide spaced letters that darken towards the bottom. As tall as a workout's name, so the week under it stays
/// where it is.
private struct RestDayTitle: View {
    var body: some View {
        // The empty line of a workout's name gives the height.
        Text(verbatim: " ").font(DSFont.numericLarge).frame(maxWidth: .infinity)
            .overlay {
                Text("workout.rest.day")
                    .font(DSFont.restDay).tracking(3)
                    .foregroundStyle(LinearGradient(
                        colors: [DSColor.textPrimary, DSColor.textPrimary.opacity(0.45)], startPoint: .top, endPoint: .bottom
                    ))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    // The space after the last letter.
                    .padding(.trailing, -3)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("workout.rest.day"))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("today-rest-day")
    }
}

/// The one button under the week. It opens the day's page, where an exercise is picked and its sets are logged; on a rest day
/// two stand there: one lists the workouts of the programs, the other adds cardio.
struct DayStartButton: View {
    /// Nil on a rest day.
    let day: RoutineDaySnapshot?
    /// A workout was logged on this day already.
    var isDone = false
    let choices: [WorkoutChoice]
    let art: [UUID: TrainingArt]
    let onOpen: () -> Void
    let onPick: (WorkoutChoice) -> Void
    let onCardio: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isPicking = false
    @State private var picked: WorkoutChoice?
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var presenter: ActiveWorkoutPresenter?

    var body: some View {
        if let presenter, presenter.hasActiveWorkout {
            ResumeWorkoutButton(presenter: presenter)
        } else if let day {
            if isDone {
                WorkoutQuietButton(title: "workout.start.again", systemImage: "arrow.counterclockwise", action: onOpen)
                    .disabled(day.exercises.isEmpty)
                    .accessibilityIdentifier("today-start")
            } else {
                WorkoutActionButton("workout.start.now", systemImage: "play.fill", action: onOpen)
                    .disabled(day.exercises.isEmpty)
                    .opacity(day.exercises.isEmpty ? 0.45 : 1)
                    .accessibilityIdentifier("today-start")
            }
        } else {
            restDay
        }
    }

    /// "Pick a workout or do cardio".
    private var restDay: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: Spacing.sm)) : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            if choices.isEmpty {
                WorkoutActionButton("workout.start.now", size: .half) { Task { await presenter?.startEmpty(container: container) } }
                    .accessibilityIdentifier("today-start")
            } else {
                WorkoutActionButton("workout.pick.button", size: .half) { isPicking = true }
                    .accessibilityIdentifier("today-pick-workout")
                    // The page opens once the sheet is gone, not behind it.
                    .sheet(isPresented: $isPicking) {
                        if let picked { onPick(picked) }
                        picked = nil
                    } content: {
                        WorkoutPickerSheet(entries: choices, art: art) { picked = $0; isPicking = false }
                    }
            }
            Text("workout.pick.or").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).fixedSize()
            WorkoutQuietButton(title: "workout.pick.cardio", size: .half, action: onCardio)
                .accessibilityIdentifier("today-cardio")
        }
    }
}

/// A program day that can be picked.
struct WorkoutChoice: Identifiable {
    let routine: RoutineSnapshot
    let day: RoutineDaySnapshot
    var id: UUID { day.id }

    /// Every day that holds an exercise.
    static func all(in routines: [RoutineSnapshot]) -> [WorkoutChoice] {
        routines.flatMap { routine in routine.days.map { WorkoutChoice(routine: routine, day: $0) } }.filter { !$0.day.exercises.isEmpty }
    }
}

/// Every workout of the programs as pictures, two in a row; a tap opens it.
private struct WorkoutPickerSheet: View {
    let entries: [WorkoutChoice]
    let art: [UUID: TrainingArt]
    let onPick: (WorkoutChoice) -> Void
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let column = GridItem(.flexible(), spacing: Spacing.sm + 4)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                WorkoutSectionTitle("workout.pick.button")
                LazyVGrid(columns: typeSize.isAccessibilitySize ? [column] : [column, column], spacing: Spacing.sm + 4) {
                    ForEach(entries) { entry in
                        Button { onPick(entry) } label: {
                            PhotoCard(
                                art: art[entry.day.id] ?? .full,
                                title: entry.day.name.isEmpty ? entry.routine.name : entry.day.name,
                                subtitle: RoutineDayView.summary(entry.day, locale: locale)
                            )
                            .frame(height: typeSize.isAccessibilitySize ? 216 : 152)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityIdentifier("workout-picker-day")
                    }
                }
            }
            .padding(Spacing.md).padding(.top, Spacing.sm)
        }
        .flatSheet([.medium, .large])
        .presentationDragIndicator(.visible)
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

    var body: some View {
        let exercises = day.exercises.count
        let sets = day.exercises.reduce(0) { $0 + $1.input.targetSets }
        AdaptiveRow(spacing: Spacing.sm) {
            Group {
                WorkoutFigure(value: "\(exercises)", label: exercises == 1 ? "workout.figure.exercises.one" : "workout.figure.exercises")
                WorkoutFigure(value: "\(sets)", label: sets == 1 ? "workout.figure.sets.one" : "workout.figure.sets")
                WorkoutFigure(value: "\(RoutineDayView.estimatedMinutes(day))", label: "workout.figure.minutes")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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

/// A large title and a sentence.
struct HeroWords: View {
    let title: LocalizedStringKey
    var message: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                .lineLimit(3).minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            if let message { Text(message).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

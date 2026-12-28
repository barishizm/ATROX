import DataKit
import DesignSystem
import SwiftUI

/// What follows a finished workout: the next day of the program and how much of today's protein is still open.
struct AfterWorkout: Equatable {
    struct Next: Equatable {
        let name: String
        let exerciseCount: Int
        /// Nil without a weekly plan: simply the one whose turn it is.
        let date: Date?
        var art: TrainingArt?
    }

    struct Protein: Equatable {
        let eaten: Int
        let target: Int
        var left: Int { max(target - eaten, 0) }
        var progress: Double { target > 0 ? min(Double(eaten) / Double(target), 1) : 0 }
    }

    /// The muscles this workout sends to rest, and when the last of them is ready.
    struct Rest: Equatable {
        let muscles: [Muscle]
        let readyAt: Date
    }

    var next: Next?
    var rest: Rest?
    var protein: Protein?

    var isEmpty: Bool { next == nil && rest == nil && protein == nil }

    /// Of everything that rests now, what this workout trained: its rest is counted from the end of the workout.
    static func rest(_ report: RecoveryReport, endedAt: Date, now: Date) -> Rest? {
        let names = report.resting(at: now).filter { report.muscles[$0]?.trainedAt == min(endedAt, now) }
        guard let readyAt = report.readyAt(names, now: now) else { return nil }
        return Rest(muscles: names.compactMap(Muscle.init(rawValue:)), readyAt: readyAt)
    }

    /// - Parameters:
    ///   - week: `Calendar` weekday (1 = Sunday) → program day.
    ///   - today: the day the workout began. `now`: when it was finished, if that was later.
    ///   - done: the program day that was just trained, if it was one.
    static func next(
        routines: [RoutineSnapshot], week: [Int: UUID], done: UUID?, today: Date, now: Date? = nil, calendar: Calendar, pictures: [UUID: TrainingArt] = [:]
    ) -> Next? {
        func make(_ id: UUID?, on date: Date?) -> Next? {
            for routine in routines {
                guard let day = routine.days.first(where: { $0.id == id }) else { continue }
                guard !day.exercises.isEmpty else { return nil }
                return Next(
                    name: day.name.isEmpty ? routine.name : day.name, exerciseCount: day.exercises.count, date: date, art: pictures[day.id]
                )
            }
            return nil
        }
        let weekday = calendar.component(.weekday, from: today)
        let earliest = calendar.startOfDay(for: now ?? today)
        for offset in 1...7 {
            // A forgotten workout is finished days later: what lay in between is over.
            if let day = calendar.date(byAdding: .day, value: offset, to: today), day < earliest { continue }
            let id = week[(weekday - 1 + offset) % 7 + 1]
            if let next = make(id, on: calendar.date(byAdding: .day, value: offset, to: today)) { return next }
        }
        return make(NextWorkout.following(done, in: routines), on: nil)
    }
}

extension AppContainer {
    func afterWorkout(_ workout: WorkoutSnapshot, now: Date = Date()) async -> AfterWorkout {
        guard let modelContainer else { return AfterWorkout() }
        let calendar = Calendar.current
        let routines = (try? await SwiftDataRoutineRepository(modelContainer: modelContainer).all(userId: workout.userId)) ?? []
        var result = AfterWorkout()
        result.next = AfterWorkout.next(
            routines: routines, week: planStore(for: workout.userId).dayByWeekday, done: workout.routineDayId,
            // Counted from the day it began: after midnight today's workout is still ahead.
            today: workout.startedAt, now: now, calendar: calendar,
            pictures: await dayPictures(items: exerciseItems())
        )
        if let endedAt = workout.endedAt {
            let report = await TrainingStats(modelContainer: modelContainer, clock: { now }).recovery(userId: workout.userId)
            result.rest = AfterWorkout.rest(report, endedAt: endedAt, now: now)
        }
        let food = SwiftDataNutritionRepository(modelContainer: modelContainer)
        let start = calendar.startOfDay(for: now)
        if let target = try? await food.target(userId: workout.userId)?.values.proteinG, target > 0,
           let end = calendar.date(byAdding: .day, value: 1, to: start),
           let entries = try? await food.entries(userId: workout.userId, from: start, to: end) {
            result.protein = .init(eaten: Int(entries.reduce(0) { $0 + $1.input.proteinG }.rounded()), target: Int(Double(target).rounded()))
        }
        return result
    }
}

/// The end of the story points ahead: when the next workout is, and what today's food still needs.
struct WorkoutNextSection: View {
    let after: AfterWorkout
    let onFood: () -> Void
    @Environment(\.locale) private var locale
    @State private var isRevealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("summary.next")
            if let next = after.next { workout(next) }
            if let rest = after.rest { resting(rest) }
            if let protein = after.protein { food(protein) }
        }
        .onScrollVisibilityChange(threshold: 0.3) { if $0 { isRevealed = true } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary-next")
    }

    private func workout(_ next: AfterWorkout.Next) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: when(next.date)).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
            Text(verbatim: next.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
            Text("summary.next.exercises \(next.exerciseCount)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .bottomLeading)
        .padding(Spacing.md)
        .background {
            if let art = next.art {
                FocusedPicture(art: art)
                    .overlay { LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.15)], startPoint: .bottomLeading, endPoint: .topTrailing) }
            } else {
                Color.black
            }
        }
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("summary-next-workout")
    }

    private func resting(_ rest: AfterWorkout.Rest) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.sm) {
                    Text("summary.rest.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    ReadyTime(date: rest.readyAt, now: .now)
                }
                Text(verbatim: Array(rest.muscles.prefix(4)).phrase(locale: locale)).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary-rest")
    }

    private func when(_ date: Date?) -> String {
        guard let date else { return LocalizedText.text("summary.next.turn", locale: locale) }
        if Calendar.current.isDateInTomorrow(date) { return LocalizedText.text("summary.next.tomorrow", locale: locale) }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }

    private func food(_ protein: AfterWorkout.Protein) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("summary.protein.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: "\(protein.eaten) / \(protein.target) g").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                }
                Capsule().fill(DSColor.surfaceRaised).frame(height: 8)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(DSColor.accent).frame(width: isRevealed ? proxy.size.width * protein.progress : 0)
                        }
                    }
                    .clipShape(Capsule())
                    .dsAnimation(DSMotion.draw, value: isRevealed)
                    .accessibilityHidden(true)
                Text(protein.left > 0 ? "summary.protein.left \(protein.left)" : "summary.protein.done")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                if protein.left > 0 {
                    SecondaryButton("summary.protein.add", systemImage: "fork.knife") { onFood() }.accessibilityIdentifier("summary-add-food")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("summary-protein")
    }
}

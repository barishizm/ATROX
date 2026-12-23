import DataKit
import DesignSystem
import SwiftUI

/// The photograph a training day wears: chosen by the muscles it works, so "Legs" shows a squat whatever it is called.
enum TrainingArt: String {
    case push, pull, legs, deadlift, arms, shoulders, core, full, rest
    /// A second picture of the same work, for the second such day of a program.
    case push2, pull2, legs2, deadlift2, arms2, shoulders2
    /// A rack of dumbbells and a bench in the locker room, for pages that are not about one day.
    case rack, locker
    /// Hands in a cloud of chalk: a workout is over.
    case clap
    /// Two dumbbells in chalk dust, for pages that are not about one day.
    case chalk
    /// A plate, for what is about eating.
    case meal

    var image: Image { Image(self == .meal ? "MealLunchPhoto" : "Train" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()) }

    /// How far down the picture its subject sits, so a wide card can show that part of it.
    var focus: CGFloat { PhotoFocus.of(rawValue) }

    private static let groups: [(art: TrainingArt, muscles: Set<String>)] = [
        (.push, ["chest"]),
        (.pull, ["lats", "middle back", "traps"]),
        (.legs, ["quadriceps", "glutes", "calves", "adductors", "abductors"]),
        (.deadlift, ["hamstrings", "lower back"]),
        (.shoulders, ["shoulders", "neck"]),
        (.arms, ["biceps", "triceps", "forearms"]),
        (.core, ["abdominals"]),
    ]

    /// The other picture of the same work.
    private var second: TrainingArt? {
        switch self {
        case .push: .push2
        case .pull: .pull2
        case .legs: .legs2
        case .deadlift: .deadlift2
        case .arms: .arms2
        case .shoulders: .shoulders2
        default: nil
        }
    }

    /// Best first, by how much work each group gets.
    static func ranking(load: [(muscles: [String], amount: Double)]) -> [TrainingArt] {
        var weight: [TrainingArt: Double] = [:]
        for entry in load {
            let muscles = Set(entry.muscles.map { $0.replacingOccurrences(of: "_", with: " ") })
            for group in groups where !group.muscles.isDisjoint(with: muscles) { weight[group.art, default: 0] += entry.amount }
        }
        let ranked = groups.map(\.art).filter { weight[$0] != nil }.sorted { (weight[$0] ?? 0) > (weight[$1] ?? 0) }
        let lower = (weight[.legs] ?? 0) + (weight[.deadlift] ?? 0)
        let upper = weight.values.reduce(0, +) - lower
        // Squats and presses on one day: a whole body day.
        if lower > 0, upper > 0, min(lower, upper) / max(lower, upper) > 0.4 { return [.full] + ranked }
        return ranked.isEmpty ? [.full] : ranked
    }

    /// One picture per day of a program; two days only share one when nothing else fits. Always asked for a whole program, so a
    /// day wears the same picture on every screen.
    static func assign(_ days: [RoutineDaySnapshot], item: (ExerciseRef) -> ExerciseListItem?) -> [UUID: TrainingArt] {
        var used: Set<TrainingArt> = []
        var result: [UUID: TrainingArt] = [:]
        for day in days {
            // The first exercise weighs double: it names the day.
            let ranked = ranking(load: day.exercises.enumerated().map { index, exercise in
                (item(exercise.ref)?.primaryMuscles ?? [], Double(max(exercise.input.targetSets, 1)) * (index == 0 ? 2 : 1))
            })
            let art = ranked.flatMap { [$0, $0.second].compactMap(\.self) }.first { !used.contains($0) } ?? ranked[0]
            used.insert(art)
            result[day.id] = art
        }
        return result
    }

    /// The picture of a workout that is already done: the one its program day wears, else the one of what was trained.
    static func of(_ workout: WorkoutSnapshot, items: [String: ExerciseListItem], days: [UUID: TrainingArt] = [:]) -> TrainingArt {
        if let day = workout.routineDayId, let art = days[day] { return art }
        return ranking(load: workout.exercises.enumerated().map { index, exercise in
            (items[HistoryContext.id(of: exercise.ref)]?.primaryMuscles ?? [], Double(max(exercise.sets.count, 1)) * (index == 0 ? 2 : 1))
        })[0]
    }

    static func assign(_ routines: [RoutineSnapshot], items: [String: ExerciseListItem]) -> [UUID: TrainingArt] {
        routines.reduce(into: [:]) { result, routine in
            result.merge(assign(routine.days) { items[HistoryContext.id(of: $0)] }) { first, _ in first }
        }
    }
}

/// A full-width photograph that sinks into black, with the day's words on its dark lower part. It runs up behind the header
/// and the status bar, stretches when the page is pulled down, and is dark in both appearances.
struct PhotoHero<Content: View>: View {
    let art: TrainingArt
    /// How far above its own top the picture reaches: header and status bar.
    let topInset: CGFloat
    /// Free picture between the header and the words.
    var opening: CGFloat = 184
    /// The page has its own header, which gets a ground as soon as the page moves; the bars then leave the picture early.
    var hasPinnedHeader = false
    /// The width of the words, where the page below keeps to a column.
    var column: CGFloat = .infinity
    @ViewBuilder let content: () -> Content
    @Environment(\.isWide) private var isWide
    /// The bars at the top stand on the picture, so they are written in white in the light appearance too.
    @State private var isUnderBars = true

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) { content() }
            .frame(maxWidth: column, alignment: .leading)
            .padding(.top, opening)
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: column == .infinity ? .leading : .center)
            .background {
                GeometryReader { proxy in
                    HeroPicture(art: art, height: proxy.size.height + topInset)
                        .visualEffect { [isWide] view, proxy in
                            let frame = proxy.frame(in: .global), pull = max(0, frame.minY)
                            let stretch = 1 + pull / max(frame.height, 1)
                            // Beside another column it only grows upwards.
                            return view.scaleEffect(x: isWide ? 1 : stretch, y: stretch, anchor: .bottom)
                        }
                        .offset(y: -topInset)
                }
                .accessibilityHidden(true)
            }
            .environment(\.colorScheme, .dark)
            .onGeometryChange(for: Bool.self, of: { [topInset, hasPinnedHeader] proxy in
                let frame = proxy.frame(in: .global)
                return hasPinnedHeader ? frame.minY > topInset - Spacing.md : frame.maxY > topInset
            }, action: { isUnderBars = $0 })
            .barsOnPhoto(isUnderBars)
    }
}

extension View {
    /// Cards in a row that scrolls sideways: the ones at the edges stand a little back.
    func carouselCard() -> some View {
        scrollTransition(.interactive, axis: .horizontal) { view, phase in
            view.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.6)
        }
    }
}

/// The picture of a hero with its fades, `height` tall from the top edge of the screen.
struct HeroPicture: View {
    let art: TrainingArt
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isWide) private var isWide
    @State private var hasSettled = false

    var body: some View {
        let moves = !reduceMotion
        GeometryReader { proxy in
            let imageHeight = proxy.size.width * 1.25
            // Across a wide window the picture is far taller than the hero, so it is moved up to its subject.
            let lift = isWide ? min(0, max(height - imageHeight, height * 0.42 - imageHeight * art.focus)) : 0
            ZStack(alignment: .top) {
                Color.black
                art.image.resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: imageHeight)
                    .clipped()
                    .offset(y: lift)
                    .id(art)
                    .transition(.opacity)
                    .scaleEffect(hasSettled || reduceMotion ? 1 : 1.1)
                    .dsAnimation(DSMotion.draw, value: hasSettled)
                    // The picture trails the page a little, so the words slide over it.
                    .visualEffect { view, proxy in
                        view.offset(y: moves ? max(0, -proxy.frame(in: .global).minY) * 0.25 : 0)
                    }
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.5), location: 0), .init(color: .black.opacity(0), location: 0.28),
                        .init(color: .black.opacity(0), location: 0.5), .init(color: .black.opacity(0.88), location: 0.86),
                        .init(color: .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                // A short hero ends before the picture does: it is black at its own lower edge.
                .frame(height: min(imageHeight, height) + 1)
            }
            .frame(width: proxy.size.width, height: height, alignment: .top)
            // In a column of a wide window the picture has no screen edge to end at.
            .overlay { if isWide { ColumnEdges() } }
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.xl, bottomTrailingRadius: Radius.xl, style: .continuous))
        }
        .frame(height: height)
        .onAppear { hasSettled = true }
    }
}

/// How far a `List` has scrolled, read only by the picture behind it, so the rows are not laid out again on every frame.
@MainActor @Observable
final class ScrollShift {
    private(set) var y: CGFloat = 0
    /// The photograph still reaches the bars at the top.
    private(set) var isUnderBars = true

    func move(to y: CGFloat, height: CGFloat) {
        self.y = y
        let under = height - y > 110
        if under != isUnderBars { isUnderBars = under }
    }
}

/// The photograph behind a `List`, whose rows cannot reach the edges of the screen: it follows the page.
struct ListHeroPicture: View {
    let art: TrainingArt
    let height: CGFloat
    let shift: ScrollShift

    var body: some View {
        let pull = max(0, -shift.y)
        HeroPicture(art: art, height: height)
            .scaleEffect(1 + pull / max(height, 1), anchor: .top)
            .offset(y: -max(0, shift.y))
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// The photograph filling whatever it is laid behind, moved so that its subject stands in the upper half.
struct FocusedPicture: View {
    let art: TrainingArt

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, proxy.size.height / 1.25), height = width * 1.25
            let y = min(0, max(proxy.size.height - height, proxy.size.height * 0.42 - height * art.focus))
            art.image.resizable().frame(width: width, height: height)
                .offset(x: (proxy.size.width - width) / 2, y: y)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// A small square of the photograph, for rows that stand for a training day.
struct TrainingThumb: View {
    let art: TrainingArt
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 60

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        Color.black
            .overlay { FocusedPicture(art: art) }
            .frame(width: min(side, 84), height: min(side, 84))
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// A program day as a picture card.
struct PhotoCard: View {
    let art: TrainingArt
    let title: String
    let subtitle: String
    /// A sentence between the title and the subtitle.
    var detail: String?
    var badge: LocalizedStringKey?
    var titleFont = DSFont.title

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if let badge {
                Text(badge).font(DSFont.caption.weight(.bold)).foregroundStyle(DSColor.onAccent)
                    .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                    .background(DSColor.accentFill, in: Capsule())
            }
            Spacer(minLength: 0)
            Text(verbatim: title).font(titleFont).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(.leading)
            if let detail {
                Text(verbatim: detail).font(DSFont.callout).foregroundStyle(.white.opacity(0.85)).lineLimit(2).multilineTextAlignment(.leading)
            }
            if !subtitle.isEmpty {
                Text(verbatim: subtitle).font(DSFont.footnote).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            Color.black
                .overlay { FocusedPicture(art: art) }
                .overlay {
                    LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85)], startPoint: UnitPoint(x: 0.5, y: 0.3), endPoint: .bottom)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

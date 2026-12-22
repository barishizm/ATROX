import DataKit
import DesignSystem
import SwiftUI

/// The photograph a training day wears: chosen by the muscles it works, so "Legs" shows a squat whatever it is called.
enum TrainingArt: String, CaseIterable {
    case push, pull, legs, deadlift, arms, shoulders, full, rest

    var image: Image { Image("Train" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()) }

    private static let groups: [(art: TrainingArt, muscles: Set<String>)] = [
        (.push, ["chest"]),
        (.pull, ["lats", "middle back", "traps"]),
        (.legs, ["quadriceps", "glutes", "calves", "adductors", "abductors"]),
        (.deadlift, ["hamstrings", "lower back"]),
        (.shoulders, ["shoulders", "neck"]),
        (.arms, ["biceps", "triceps", "forearms"]),
        (.full, ["abdominals"]),
    ]

    /// Best first: how many sets of the day go to each group; the first exercise weighs double, it names the day.
    static func ranking(_ day: RoutineDaySnapshot, items: [String: ExerciseListItem]) -> [TrainingArt] {
        var weight: [TrainingArt: Double] = [:]
        for (index, exercise) in day.exercises.enumerated() {
            let muscles = Set((items[HistoryContext.id(of: exercise.ref)]?.primaryMuscles ?? []).map { $0.replacingOccurrences(of: "_", with: " ") })
            for group in groups where !group.muscles.isDisjoint(with: muscles) {
                weight[group.art, default: 0] += Double(max(exercise.input.targetSets, 1)) * (index == 0 ? 2 : 1)
            }
        }
        let ranked = groups.map(\.art).filter { weight[$0] != nil }
            .sorted { (weight[$0] ?? 0) > (weight[$1] ?? 0) }
        let lower = (weight[.legs] ?? 0) + (weight[.deadlift] ?? 0)
        let upper = weight.values.reduce(0, +) - lower
        // Squats and presses on one day: a whole body day.
        if lower > 0, upper > 0, min(lower, upper) / max(lower, upper) > 0.4 { return [.full] + ranked }
        return ranked.isEmpty ? [.full] : ranked
    }

    /// One picture per day; two days of a program only share one when nothing else fits.
    static func assign(_ days: [RoutineDaySnapshot], items: [String: ExerciseListItem]) -> [UUID: TrainingArt] {
        var used: Set<TrainingArt> = []
        var result: [UUID: TrainingArt] = [:]
        for day in days {
            let ranked = ranking(day, items: items)
            let art = ranked.first { !used.contains($0) } ?? ranked[0]
            used.insert(art)
            result[day.id] = art
        }
        return result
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
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) { content() }
            .padding(.top, opening)
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GeometryReader { picture($0.size) }.accessibilityHidden(true) }
            .environment(\.colorScheme, .dark)
    }

    private func picture(_ size: CGSize) -> some View {
        let imageHeight = size.width * 1.25, height = size.height + topInset
        let inset = topInset, moves = !reduceMotion
        return ZStack(alignment: .top) {
            Color.black
            art.image.resizable().scaledToFill()
                .frame(width: size.width, height: imageHeight)
                .clipped()
                .id(art)
                .transition(.opacity)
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
            .frame(height: imageHeight + 1)
        }
        .frame(width: size.width, height: height, alignment: .top)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.xl, bottomTrailingRadius: Radius.xl, style: .continuous))
        .visualEffect { view, proxy in
            let pull = max(0, proxy.frame(in: .global).minY)
            return view.scaleEffect(1 + pull / max(height, 1), anchor: .bottom)
        }
        .offset(y: -inset)
    }
}

/// A program day as a picture card.
struct PhotoCard: View {
    let art: TrainingArt
    let title: String
    let subtitle: String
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
            Text(verbatim: subtitle).font(DSFont.footnote).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            Color.black
                .overlay(alignment: .top) { art.image.resizable().scaledToFill() }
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

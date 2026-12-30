import DataKit
import DesignSystem
import SwiftUI

/// The last year as dots, one for each day: brass with a workout, white with food in the diary, half and half with both. A column
/// is a week from Monday to Sunday; this week stands at the end, older ones are a swipe away. A tap says what a day was.
struct ProfileDays: View {
    let days: ActiveDays
    /// The day that was tapped, by its number.
    @State private var picked: Int?
    @Environment(\.locale) private var locale

    static let workout = DSColor.highlightFill
    static let food = DSColor.nutritionGreen

    var body: some View {
        let cell = days.cells.first { $0.day == picked }
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("profile.days.title")
            Card {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    DayDots(days: days, picked: $picked, reading: cell.map(reading) ?? "")
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    // One line for both, so the card keeps its height.
                    ZStack(alignment: .leading) {
                        legend.opacity(cell == nil ? 1 : 0)
                        if let cell { line(cell).dsTransition(.opacity).accessibilityHidden(true) }
                    }
                }
            }
        }
        .haptic(.selection, trigger: picked)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-days")
    }

    private var legend: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.md) {
            entry("rewards.goal.workout", days: days.workoutDays, tint: Self.workout)
            entry("rewards.goal.meals", days: days.foodDays, tint: Self.food)
        }
    }

    private func entry(_ title: LocalizedStringKey, days count: Int, tint: Color) -> some View {
        HStack(spacing: Spacing.sm - 2) {
            Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm - 2) {
                Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                Text("nutrition.streak.run.days \(count)").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func line(_ cell: CalendarCell) -> some View {
        AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(verbatim: date(cell)).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: words(cell)).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func reading(_ cell: CalendarCell) -> String { "\(date(cell)), \(words(cell))" }

    private func date(_ cell: CalendarCell) -> String {
        let style = Date.FormatStyle(locale: locale).weekday(.wide).day().month(.wide)
        let isThisYear = Calendar.current.isDate(cell.date, equalTo: .now, toGranularity: .year)
        return cell.date.formatted(isThisYear ? style : style.year())
    }

    private func words(_ cell: CalendarCell) -> String {
        LocalizedText.string(Self.key(hasWorkout: cell.workouts > 0, hasFood: days.food.contains(cell.day)), locale: locale)
    }

    nonisolated static func key(hasWorkout: Bool, hasFood: Bool) -> String {
        switch (hasWorkout, hasFood) {
        case (true, true): "profile.days.both"
        case (true, false): "rewards.goal.workout"
        case (false, true): "rewards.goal.meals"
        case (false, false): "nutrition.streak.day.none"
        }
    }
}

/// Dots in columns of seven, sized so that whole weeks fill the width from edge to edge.
struct DotGrid: Equatable {
    /// Between two dots, as a share of one.
    static let gap: CGFloat = 0.28
    let side: CGFloat
    /// Weeks that stand side by side without a swipe.
    let visible: Int

    init(width: CGFloat, ideal: CGFloat = 14) {
        visible = max(Int((width / ideal + Self.gap) / (1 + Self.gap)), 1)
        side = max(width, 0) / Self.span(visible)
    }

    /// From one dot to the next.
    var step: CGFloat { side * (1 + Self.gap) }
    func length(_ dots: Int) -> CGFloat { side * Self.span(dots) }

    private static func span(_ dots: Int) -> CGFloat { CGFloat(dots) + CGFloat(max(dots - 1, 0)) * gap }
}

/// The dots, the months above them and the letters of the weekdays beside them.
private struct DayDots: View {
    let days: ActiveDays
    @Binding var picked: Int?
    /// The picked day in words, for who does not see the line below.
    let reading: String
    /// Height of the months and width of the letters.
    @ScaledMetric(relativeTo: .caption2) private var head: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var lead: CGFloat = 20
    @Environment(\.locale) private var locale

    var body: some View {
        DotFrame(head: head, lead: lead) {
            GeometryReader { proxy in
                let grid = DotGrid(width: proxy.size.width - lead)
                // Someone who began lately sees one full width; the empty year before it says nothing.
                let first = max(min(days.firstWeek ?? days.weeks, days.weeks - grid.visible), 0)
                HStack(alignment: .top, spacing: 0) {
                    letters(grid)
                    ScrollView(.horizontal) { dots(grid, from: first) }
                        .scrollIndicators(.hidden)
                        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                        .scrollTargetBehavior(WholeWeeks(step: grid.step))
                        .defaultScrollAnchor(.trailing)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("profile.days.title"))
        .accessibilityValue(Text(verbatim: reading))
        .accessibilityAdjustableAction { step($0) }
    }

    private func letters(_ grid: DotGrid) -> some View {
        VStack(alignment: .leading, spacing: grid.side * DotGrid.gap) {
            ForEach(days.cells.prefix(7)) { cell in
                Text(verbatim: cell.date.formatted(.dateTime.weekday(.narrow).locale(locale)))
                    .font(DSFont.axis).foregroundStyle(DSColor.textTertiary)
                    .frame(height: grid.side)
            }
        }
        .padding(.top, head)
        .frame(width: lead, alignment: .leading)
    }

    private func dots(_ grid: DotGrid, from first: Int) -> some View {
        Canvas { context, _ in
            for cell in days.cells where cell.week >= first {
                let origin = CGPoint(x: CGFloat(cell.week - first) * grid.step, y: head + CGFloat(cell.weekday) * grid.step)
                draw(cell, in: CGRect(origin: origin, size: CGSize(width: grid.side, height: grid.side)), on: context)
            }
        }
        .frame(width: grid.length(days.weeks - first), height: head + grid.length(7))
        .overlay(alignment: .topLeading) { months(grid, from: first) }
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { tap in pick(at: tap.location, in: grid, from: first) })
    }

    private func months(_ grid: DotGrid, from first: Int) -> some View {
        ZStack(alignment: .topLeading) {
            // The width of the dots: without it the names would begin at the first of them.
            Color.clear.frame(width: grid.length(days.weeks - first), height: head)
            ForEach(days.months(from: first)) { month in
                let start = CGFloat(month.week - first) * grid.step
                Text(verbatim: month.date.formatted(.dateTime.month(.abbreviated).locale(locale)))
                    .font(DSFont.axis).foregroundStyle(DSColor.textTertiary)
                    .fixedSize()
                    // A month that begins this week has no room to its right and ends with its week.
                    .alignmentGuide(.leading) { name in month.week == days.weeks - 1 ? name.width - start - grid.side : -start }
                    // Half a name at the edge is no name.
                    .scrollTransition(.interactive.threshold(.visible), axis: .horizontal) { name, phase in name.opacity(phase.isIdentity ? 1 : 0) }
            }
        }
    }

    private func draw(_ cell: CalendarCell, in rect: CGRect, on context: GraphicsContext) {
        let isPicked = cell.day == picked, isToday = cell.day == days.cells.last?.day
        let hasWorkout = cell.workouts > 0, hasFood = days.food.contains(cell.day)
        let ring = Path(ellipseIn: rect.insetBy(dx: 0.75, dy: 0.75))
        if isPicked { context.stroke(ring, with: .color(DSColor.textPrimary), lineWidth: 1.5) }
        // The picked one makes room for its ring instead of reaching into its neighbours.
        let dot = isPicked ? rect.insetBy(dx: rect.width * 0.22, dy: rect.width * 0.22) : rect
        if hasWorkout, hasFood {
            context.fill(Self.half(of: dot, from: 135), with: .color(ProfileDays.workout))
            context.fill(Self.half(of: dot, from: 315), with: .color(ProfileDays.food))
        } else if hasWorkout || hasFood {
            context.fill(Path(ellipseIn: dot), with: .color(hasWorkout ? ProfileDays.workout : ProfileDays.food))
        } else if isToday {
            // Still open.
            if !isPicked { context.stroke(ring, with: .color(DSColor.textPrimary.opacity(0.6)), lineWidth: 1.5) }
        } else {
            context.fill(Path(ellipseIn: dot), with: .color(DSColor.textPrimary.opacity(0.1)))
        }
    }

    /// Half a dot, clockwise from an angle.
    private static func half(of rect: CGRect, from start: Double) -> Path {
        Path { path in
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                startAngle: .degrees(start), endAngle: .degrees(start + 180), clockwise: false
            )
            path.closeSubpath()
        }
    }

    private func pick(at point: CGPoint, in grid: DotGrid, from first: Int) {
        let week = first + Int(point.x / grid.step), weekday = Int((point.y - head) / grid.step)
        let hit = point.y >= head ? days.cells.first { $0.week == week && $0.weekday == weekday } : nil
        withMotion(DSMotion.state) { picked = hit?.day == picked ? nil : hit?.day }
    }

    /// Day by day for who cannot tap a dot; begins with today.
    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard let today = days.cells.last?.day, let oldest = days.cells.first?.day else { return }
        picked = picked.map { min(max($0 + (direction == .increment ? 1 : -1), oldest), today) } ?? today
    }
}

/// As tall as seven dots that fill the width it is given, and the names above them.
private struct DotFrame: Layout {
    let head: CGFloat
    let lead: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        return CGSize(width: width, height: head + DotGrid(width: width - lead).length(7))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// Comes to rest with a whole week at the edge.
private struct WholeWeeks: ScrollTargetBehavior {
    let step: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard step > 0 else { return }
        target.rect.origin.x = (target.rect.origin.x / step).rounded() * step
    }
}

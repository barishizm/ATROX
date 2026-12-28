import DataKit
import DesignSystem
import SwiftUI

/// The two halves of the nutrition screen.
enum NutritionTab: String, CaseIterable, Identifiable {
    case diary, recipes
    var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .diary: "nutrition.tab.diary"
        case .recipes: "nutrition.tab.recipes"
        }
    }
}

/// The day on the left, which opens the calendar; the streak and the XP on the right.
struct NutritionHeader: View {
    let title: String
    /// Used when `title` does not fit on one line.
    let shortTitle: String
    let streak: StreakHistory
    let rewards: RewardCenter
    /// Nothing lies over the header, so what was earned can be shown on it.
    let isUncovered: Bool
    let onStreak: () -> Void
    let onCalendar: () -> Void
    let onXP: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var flameSize: CGFloat = 19
    /// The streak as last seen: behind the real one while something lies over the header, so that the flame lights up in sight.
    @State private var seen: StreakHistory?
    @State private var flares = 0
    @State private var thaws = 0

    private struct Moment: Equatable {
        let streak: StreakHistory
        let isUncovered: Bool
    }

    var body: some View {
        let shown = seen ?? streak
        HStack(spacing: Spacing.sm) {
            Button(action: onCalendar) {
                ViewThatFits(in: .horizontal) {
                    day(title)
                    // The whole date a little smaller before a shortened one.
                    day(title, isSmall: true)
                    day(shortTitle)
                    day(shortTitle).minimumScaleFactor(0.5)
                }
                // All the room there is: between two titles that fit differently the line would stand in the middle of it.
                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle(anchor: .leading))
            // Shortened for the eye only.
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityHint(Text("nutrition.calendar.open"))
            .accessibilityIdentifier("nutrition-calendar")
            HStack(spacing: Spacing.xs) {
                Button(action: onStreak) {
                    HStack(spacing: Spacing.xs) {
                        StreakFlame(size: flameSize, look: .init(streak: shown.current, isFrozen: shown.isFrozen))
                            .modifier(ArrivalPulse(trigger: flares, anchor: .bottom))
                            // The ice bursts when the first food after a missed day lights the flame again.
                            .overlay { Sparks(trigger: thaws, count: 8, reach: flameSize * 1.3, colors: [DSColor.iceTip, DSColor.iceFill]) }
                        Text(verbatim: "\(shown.current)").font(DSFont.headline.monospacedDigit())
                            .foregroundStyle(shown.isFrozen ? DSColor.ice : DSColor.textPrimary)
                            .contentTransition(.numericText(value: Double(shown.current)))
                            .dsAnimation(DSMotion.state, value: shown.current)
                    }
                    .fixedSize()
                    .padding(.horizontal, Spacing.xs)
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(streak.isFrozen ? Text("nutrition.streak.a11y.frozen \(streak.current)") : Text("nutrition.streak.a11y \(streak.current)"))
                .accessibilityHint(Text("nutrition.streak.hint"))
                .accessibilityIdentifier("nutrition-streak")
                XPBadge(rewards: rewards, isUncovered: isUncovered, action: onXP)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        // Both ends stand on the edges of the chosen side of the switch below, which lies this far inside its track.
        .padding(.horizontal, NutritionTabPicker.trackInset)
        .onChange(of: Moment(streak: streak, isUncovered: isUncovered), initial: true) { _, now in
            guard now.isUncovered else { return }
            let before = seen
            seen = now.streak
            guard let before, now.streak.current > before.current else { return }
            flares += 1
            if before.isFrozen { thaws += 1 }
        }
    }

    private func day(_ text: String, isSmall: Bool = false) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(verbatim: text).font(isSmall ? DSFont.subheadline.weight(.semibold) : DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Image(systemName: "chevron.down").font(DSFont.icon(.tiny, weight: .bold)).foregroundStyle(DSColor.textTertiary)
        }
        .lineLimit(1)
        .padding(.leading, -DSFont.inkInset(text, style: isSmall ? .subheadline : .headline, typeSize: typeSize))
    }
}

/// Diary | Recipes switch under the header, drawn in the button shape with the same glass thumb as every other switch.
struct NutritionTabPicker: View {
    @Binding var selection: NutritionTab
    @Namespace private var pill

    static let trackInset = Spacing.xxs

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NutritionTab.allCases) { tab in
                Button { withMotion(DSMotion.move) { selection = tab } } label: {
                    NutritionTabLabel(tab: tab)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .foregroundStyle(selection == tab ? DSColor.onGlass : DSColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                        .background {
                            if selection == tab {
                                PickerThumb().matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(DSButtonShape())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
                .accessibilityIdentifier("nutrition-tab-\(tab.rawValue)")
            }
        }
        .padding(Self.trackInset)
        .dsSurface(DSButtonShape())
        .haptic(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nutrition-tabs")
    }
}

/// A thin symbol one text size below the word, so that it does not outweigh it.
private struct NutritionTabLabel: View {
    let tab: NutritionTab
    @ScaledMetric(relativeTo: .subheadline) private var cutleryHeight: CGFloat = 15

    var body: some View {
        HStack(spacing: Spacing.sm) {
            symbol.accessibilityHidden(true)
            Text(tab.titleKey).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder private var symbol: some View {
        switch tab {
        case .diary: Image(systemName: "book").font(DSFont.subheadline.weight(.light))
        case .recipes:
            CutleryOutline()
                .stroke(style: StrokeStyle(lineWidth: cutleryHeight / 15, lineCap: .round, lineJoin: .round))
                .frame(width: cutleryHeight * CutleryOutline.aspect, height: cutleryHeight)
                // The room a system symbol keeps at its sides.
                .padding(.horizontal, Spacing.xxs)
        }
    }
}

/// Fork and knife in lines, for beside `book`: the system's `fork.knife` is solid and has no outline.
private struct CutleryOutline: Shape {
    static let aspect: CGFloat = 0.85

    /// Drawn on a grid 17 wide and 20 high.
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Fork: the outer tines and the bowl under them, then the middle tine, which goes on as the handle.
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 0, y: 6))
        path.addQuadCurve(to: CGPoint(x: 3.5, y: 9.5), control: CGPoint(x: 0, y: 9.5))
        path.addQuadCurve(to: CGPoint(x: 7, y: 6), control: CGPoint(x: 7, y: 9.5))
        path.addLine(to: CGPoint(x: 7, y: 0))
        path.move(to: CGPoint(x: 3.5, y: 0))
        path.addLine(to: CGPoint(x: 3.5, y: 20))
        // Knife: the back runs on as the handle, the blade is empty.
        path.move(to: CGPoint(x: 17, y: 20))
        path.addLine(to: CGPoint(x: 17, y: 0))
        path.addCurve(to: CGPoint(x: 12, y: 8), control1: CGPoint(x: 14, y: 0.5), control2: CGPoint(x: 12, y: 4))
        path.addLine(to: CGPoint(x: 12, y: 13))
        path.addLine(to: CGPoint(x: 17, y: 13))
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 17, y: rect.height / 20))
    }
}

/// Date picker sheet, capped at today.
struct NutritionCalendarSheet: View {
    /// One-time seed: the picker owns the value after the sheet opens.
    @State private var selection: Date
    let onSelect: (Date) -> Void
    @Environment(\.dismiss) private var dismiss

    init(selection: Date, onSelect: @escaping (Date) -> Void) {
        _selection = State(initialValue: selection)
        self.onSelect = onSelect
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                // The week starts where the phone's region starts it. With another first day the picker of iOS 26 took a tap
                // on a Sunday for the Monday before it, and the food was logged on the wrong day.
                DatePicker("nutrition.calendar.open", selection: $selection, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    // At its own height: in less room it moved up and down with every tap.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(DSColor.sheet.ignoresSafeArea())
            .navigationTitle("nutrition.calendar.open")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .confirmationAction, role: .primary) {
                    Button("nutrition.calendar.done") { onSelect(selection); dismiss() }
                }
                DSToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
            }
        }
        .flatSheet([.height(440), .large])
    }
}

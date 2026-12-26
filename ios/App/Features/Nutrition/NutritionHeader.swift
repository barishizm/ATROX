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

/// Day title on the left; streak, calendar and options on the right.
struct NutritionHeader<Options: View>: View {
    let title: Text
    /// Used when `title` does not fit on one line.
    let shortTitle: Text
    let streak: Int
    let onStreak: () -> Void
    let onCalendar: () -> Void
    @ViewBuilder let options: () -> Options

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                title.lineLimit(1)
                // Shortened for the eye only.
                shortTitle.lineLimit(1).accessibilityLabel(title)
                shortTitle.lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel(title)
            }
            .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            GlassEffectContainer(spacing: Spacing.xs) { HStack(spacing: Spacing.sm) {
                Button(action: onStreak) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: "flame.fill").foregroundStyle(streak > 0 ? DSColor.highlight : DSColor.textTertiary)
                        Text(verbatim: "\(streak)").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    }
                    .fixedSize()
                    .padding(.horizontal, Spacing.xs)
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                // A figure that can be touched, without glass of its own.
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(Text("nutrition.streak.a11y \(streak)"))
                .accessibilityHint(Text("nutrition.streak.hint"))
                .accessibilityIdentifier("nutrition-streak")
                Button(action: onCalendar) { Image(systemName: "calendar") }
                    .buttonStyle(.dsGlass(.clear, size: .icon))
                    .accessibilityLabel(Text("nutrition.calendar.open"))
                    .accessibilityIdentifier("nutrition-calendar")
                options()
            } }
            .foregroundStyle(DSColor.textPrimary)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

/// Diary | Recipes switch under the header, drawn in the button shape with the same glass thumb as every other switch.
struct NutritionTabPicker: View {
    @Binding var selection: NutritionTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NutritionTab.allCases) { tab in
                Button { withMotion(DSMotion.move) { selection = tab } } label: {
                    Text(tab.titleKey).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.6)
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
        .padding(Spacing.xxs)
        .dsSurface(DSButtonShape())
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nutrition-tabs")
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
            DatePicker("nutrition.calendar.open", selection: $selection, in: ...Date(), displayedComponents: .date)
                .environment(\.calendar, WeekPeriod.mondayCalendar(.current))
                .datePickerStyle(.graphical)
                .padding(Spacing.md)
                .frame(maxHeight: .infinity, alignment: .top)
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
        .flatSheet([.medium])
    }
}

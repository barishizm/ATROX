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
            HStack(spacing: Spacing.md) {
                Button(action: onStreak) {
                    HStack(spacing: Spacing.xxs) {
                        Image(systemName: "flame.fill").foregroundStyle(streak > 0 ? DSColor.highlight : DSColor.textTertiary)
                        Text(verbatim: "\(streak)").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    }
                    .frame(minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("nutrition.streak.a11y \(streak)"))
                .accessibilityHint(Text("nutrition.streak.hint"))
                .accessibilityIdentifier("nutrition-streak")
                Button(action: onCalendar) { Image(systemName: "calendar").font(DSFont.icon(.large)).frame(minWidth: 36, minHeight: HitTarget.minimum) }
                    .accessibilityLabel(Text("nutrition.calendar.open"))
                    .accessibilityIdentifier("nutrition-calendar")
                options()
            }
            .foregroundStyle(DSColor.textPrimary)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

/// Diary | Recipes switch under the header, drawn in the button shape with a neutral thumb, so it sits with every block colour.
struct NutritionTabPicker: View {
    @Binding var selection: NutritionTab
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NutritionTab.allCases) { tab in
                Button { withMotion(DSMotion.move) { selection = tab } } label: {
                    Text(tab.titleKey).font(DSFont.headline).lineLimit(1).minimumScaleFactor(0.6)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .foregroundStyle(selection == tab ? DSColor.background : DSColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                        .background {
                            if selection == tab {
                                DSButtonShape().fill(DSColor.textPrimary).matchedGeometryEffect(id: "pill", in: pill)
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
        .dsChromeSurface(DSButtonShape())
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
                .background(DSColor.background.ignoresSafeArea())
                .navigationTitle("nutrition.calendar.open")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("nutrition.calendar.done") { onSelect(selection); dismiss() }
                    }
                    .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
                }
        }
        .flatSheet([.medium])
    }
}

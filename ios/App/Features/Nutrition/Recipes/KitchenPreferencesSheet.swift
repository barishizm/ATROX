import DataKit
import DesignSystem
import SwiftUI

/// The kitchen answers, kept on the device for the recipes page.
struct NutritionPreferences: Codable, Equatable {
    var cooking: CookingSkill
    var time: CookingTime
    var diet: DietStyle

    private static func key(_ userId: UUID) -> String { "nutrition.preferences.\(userId.uuidString)" }

    static func load(userId: UUID, defaults: UserDefaults = .device) -> NutritionPreferences? {
        defaults.data(forKey: key(userId)).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    func save(userId: UUID, defaults: UserDefaults = .device) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key(userId)) }
    }
}

/// How somebody cooks, on one page: it only orders the recipes, so it is asked where the recipes are.
struct KitchenPreferencesSheet: View {
    let onDone: (NutritionPreferences) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var answers: NutritionPreferences

    init(current: NutritionPreferences?, onDone: @escaping (NutritionPreferences) -> Void) {
        self.onDone = onDone
        _answers = State(initialValue: current ?? NutritionPreferences(cooking: .comfortable, time: .medium, diet: .anything))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    group("nutrition.quiz.diet.title") {
                        choice(.anything, \.diet, "nutrition.quiz.diet.anything", "fork.knife")
                        choice(.vegetarian, \.diet, "nutrition.quiz.diet.vegetarian", "carrot")
                        choice(.vegan, \.diet, "nutrition.quiz.diet.vegan", "leaf")
                    }
                    group("nutrition.quiz.time.title") {
                        choice(.quick, \.time, "nutrition.quiz.time.quick", "timer")
                        choice(.medium, \.time, "nutrition.quiz.time.medium", "clock")
                        choice(.relaxed, \.time, "nutrition.quiz.time.relaxed", "hourglass")
                    }
                    group("nutrition.quiz.cooking.title") {
                        choice(.beginner, \.cooking, "nutrition.quiz.cooking.beginner", "frying.pan")
                        choice(.comfortable, \.cooking, "nutrition.quiz.cooking.comfortable", "oven")
                        choice(.expert, \.cooking, "nutrition.quiz.cooking.expert", "flame")
                    }
                }
                .padding(Spacing.md)
            }
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.kitchen.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") {
                        onDone(answers)
                        dismiss()
                    }
                    .accessibilityIdentifier("kitchen-save")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .screenIdentifier("kitchen-preferences")
    }

    private func group(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func choice<Value: Equatable>(
        _ value: Value, _ path: WritableKeyPath<NutritionPreferences, Value>, _ title: LocalizedStringKey, _ icon: String
    ) -> some View {
        SelectableCard(title, systemImage: icon, isSelected: answers[keyPath: path] == value) { answers[keyPath: path] = value }
    }
}

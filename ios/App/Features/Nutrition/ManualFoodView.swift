import DataKit
import DesignSystem
import SwiftUI

/// Typing a food in by hand, or editing a saved entry.
struct ManualFoodView: View {
    let editing: FoodEntrySnapshot?
    let onSave: (FoodEntryInput) async -> Bool
    let onClose: () -> Void
    /// Set when an entry can be deleted from here; false when that failed.
    let onDelete: (() async -> Bool)?

    @State private var name: String
    @State private var meal: MealType
    @State private var eatenAt: Date
    @State private var calories: Double
    @State private var typedCalories = false
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double
    @State private var grams: Double
    /// The portion ruler of an entry with a weight; nil for the others and for a new food.
    @State private var portion: Int?
    /// One serving as it stands now: the entry's, with what was typed over it.
    @State private var base: FoodEntryInput?
    private let scale: PortionScale?
    /// What a new food was called before this page opened.
    private let initialName: String
    @State private var saving = false
    @State private var failure: LocalizedStringKey?
    @FocusState private var focus: String?
    private static let fields = ["name", "calories", "protein", "carbs", "fat", "grams"]

    init(
        editing: FoodEntrySnapshot? = nil, name initialName: String = "", meal initialMeal: MealType? = nil, eatenAt initialTime: Date = Date(),
        onDelete: (() async -> Bool)? = nil, onSave: @escaping (FoodEntryInput) async -> Bool, onClose: @escaping () -> Void
    ) {
        self.editing = editing
        self.onDelete = onDelete
        self.onSave = onSave
        self.onClose = onClose
        let input = editing?.input
        let scale = input?.grams.flatMap { $0 > 0 ? PortionScale(grams: $0) : nil }
        self.scale = scale
        _portion = State(initialValue: scale?.start)
        self.initialName = String(initialName.prefix(TextLimit.food))
        _name = State(initialValue: input?.name ?? self.initialName)
        _meal = State(initialValue: input?.meal ?? initialMeal ?? MealType.suggested(for: Date()))
        _eatenAt = State(initialValue: input?.eatenAt ?? initialTime)
        _calories = State(initialValue: input?.calories ?? 0)
        _protein = State(initialValue: input?.proteinG ?? 0)
        _carbs = State(initialValue: input?.carbsG ?? 0)
        _fat = State(initialValue: input?.fatG ?? 0)
        _grams = State(initialValue: input?.grams ?? 0)
    }

    /// Something was typed that a stray swipe would throw away.
    private var isDirty: Bool {
        guard let input = editing?.input else { return name != initialName || calories > 0 || protein > 0 || carbs > 0 || fat > 0 || grams > 0 }
        return name != input.name || calories != input.calories || protein != input.proteinG || carbs != input.carbsG || fat != input.fatG
            || grams != (input.grams ?? 0) || meal != input.meal || eatenAt != input.eatenAt
    }

    /// Black coffee has 0 kcal: a zero counts once it was typed, or when it is what the entry says.
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && (calories > 0 || editing != nil || typedCalories) }

    var body: some View {
        NavigationStack {
            WorkoutForm {
                if let scale, let portion {
                    Section { PortionRuler(scale: scale, tick: portion, set: setPortion).padding(.vertical, Spacing.sm) }
                }
                Section {
                    TextField("nutrition.manual.name", text: $name).textLimit(TextLimit.food, $name)
                        .focused($focus, equals: "name").submitLabel(.next).onSubmit { focus = "calories" }
                        .accessibilityIdentifier("manual-name")
                    Picker("nutrition.editor.meal", selection: $meal) {
                        ForEach(MealType.allCases, id: \.self) { Text($0.titleKey).tag($0) }
                    }
                    // The system cuts the chosen meal off instead of wrapping it.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    DatePicker("nutrition.editor.time", selection: $eatenAt, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
                Section {
                    NumberField(
                        title: "nutrition.manual.calories", value: Binding(get: { calories }, set: { calories = $0; typedCalories = true }),
                        unit: "kcal", maximum: 20_000, focus: ($focus, "calories")
                    )
                    NumberField(title: "nutrition.macro.protein", value: $protein, unit: "g", maximum: 2000, focus: ($focus, "protein"))
                    NumberField(title: "nutrition.macro.carbs", value: $carbs, unit: "g", maximum: 2000, focus: ($focus, "carbs"))
                    NumberField(title: "nutrition.macro.fat", value: $fat, unit: "g", maximum: 2000, focus: ($focus, "fat"))
                    NumberField(title: "nutrition.manual.grams", value: $grams, unit: "g", maximum: 20_000, focus: ($focus, "grams"))
                } footer: {
                    if let failure { Text(failure).foregroundStyle(DSColor.error) }
                }
                if let onDelete {
                    Section {
                        Button("nutrition.entry.delete", role: .destructive) { delete(onDelete) }.foregroundStyle(DSColor.error)
                            .disabled(saving).accessibilityIdentifier("manual-delete")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle(editing == nil ? "nutrition.manual.title" : "nutrition.manual.edit")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardSteps(Self.fields, focus: $focus)
            // A new food starts with what is still missing; an entry is opened to be read first.
            .onAppear { if editing == nil { focus = name.isEmpty ? "name" : "calories" } }
            .toolbar {
                DSToolbarItem(placement: .cancellationAction) { Button("common.cancel", action: onClose) }
                DSToolbarItem(placement: .confirmationAction, role: .primary) {
                    Button("nutrition.editor.save") { save() }.disabled(!canSave || saving).accessibilityIdentifier("manual-save")
                }
            }
        }
        .interactiveDismissDisabled(isDirty)
        .screenIdentifier("manual-food")
    }

    /// Everything follows the amount, from what the entry said when it was opened, or from what was typed over it since.
    private func setPortion(_ tick: Int) {
        guard let scale, let portion, var one = base ?? editing?.input else { return }
        let shown = one.scaled(by: scale.factor(portion))
        if calories != shown.calories || protein != shown.proteinG || carbs != shown.carbsG || fat != shown.fatG || grams != (shown.grams ?? 0) {
            let factor = scale.factor(portion)
            one.calories = calories / factor
            one.proteinG = protein / factor
            one.carbsG = carbs / factor
            one.fatG = fat / factor
            one.grams = grams / factor
        }
        base = one
        self.portion = tick
        let scaled = one.scaled(by: scale.factor(tick))
        calories = scaled.calories
        protein = scaled.proteinG
        carbs = scaled.carbsG
        fat = scaled.fatG
        grams = scaled.grams ?? 0
    }

    private func delete(_ onDelete: @escaping () async -> Bool) {
        saving = true
        failure = nil
        Task {
            let deleted = await onDelete()
            saving = false
            if deleted { onClose() } else { failure = "nutrition.delete.failed" }
        }
    }

    private var scaledItems: [FoodItemDetail] {
        guard let input = editing?.input else { return [] }
        guard let scale, let portion else { return input.items }
        return input.scaled(by: scale.factor(portion)).items
    }

    private func save() {
        saving = true
        failure = nil
        let input = FoodEntryInput(
            eatenAt: eatenAt, meal: meal, name: name.trimmingCharacters(in: .whitespaces), calories: calories, proteinG: protein, carbsG: carbs,
            fatG: fat, grams: grams > 0 ? grams : nil, source: editing?.input.source ?? .manual, items: scaledItems,
            thumbnail: editing?.input.thumbnail
        )
        Task {
            let saved = await onSave(input)
            saving = false
            if saved { onClose() } else { failure = "nutrition.save.failed" }
        }
    }
}

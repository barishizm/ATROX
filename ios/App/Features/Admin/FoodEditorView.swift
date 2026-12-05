import DataKit
import DesignSystem
import SwiftUI

/// Admin-only form that corrects a product's nutrition per 100 g by barcode (and optionally a common food).
struct FoodEditorView: View {
    let remote: any ContentRemote
    let store: ContentStore?
    let lookup: any PackagedFoodService
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: AdminSaveModel
    @State private var barcode: String
    @State private var commonId = ""
    @State private var name: String
    @State private var kcal: Double
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double
    @State private var serving: Double
    @State private var looking = false
    @State private var notFound = false

    init(
        prefill: PackagedFood? = nil, remote: any ContentRemote, store: ContentStore?, lookup: any PackagedFoodService,
        onChanged: @escaping () -> Void
    ) {
        self.remote = remote
        self.store = store
        self.lookup = lookup
        self.onChanged = onChanged
        _model = State(initialValue: AdminSaveModel(remote: remote, store: store))
        _barcode = State(initialValue: prefill?.barcode ?? "")
        _name = State(initialValue: prefill?.name ?? "")
        _kcal = State(initialValue: prefill?.caloriesPer100g ?? 0)
        _protein = State(initialValue: prefill?.proteinPer100g ?? 0)
        _carbs = State(initialValue: prefill?.carbsPer100g ?? 0)
        _fat = State(initialValue: prefill?.fatPer100g ?? 0)
        _serving = State(initialValue: prefill?.servingGrams ?? 0)
    }

    private var food: CuratedFood {
        CuratedFood(
            barcode: barcode.isEmpty ? nil : barcode, commonId: commonId.isEmpty ? nil : commonId, name: name, kcalPer100g: kcal,
            proteinPer100g: protein, carbsPer100g: carbs, fatPer100g: fat, servingGrams: serving > 0 ? serving : nil
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("admin.food.key") {
                    TextField("admin.food.barcode", text: $barcode).keyboardType(.numberPad)
                    Button("admin.food.lookup") { Task { await fetch() } }.disabled(looking || !OpenFoodFacts.isValidBarcode(barcode))
                    if notFound { Text("admin.food.notFound").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
                    TextField("admin.food.commonId", text: $commonId).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("admin.food.values") {
                    TextField("admin.food.name", text: $name)
                    number("admin.food.kcal", $kcal)
                    number("admin.food.protein", $protein)
                    number("admin.food.carbs", $carbs)
                    number("admin.food.fat", $fat)
                    number("admin.food.serving", $serving)
                }
                if let failure = model.failure { Section { AdminFailureText(failure: failure) } }
            }
            .navigationTitle("admin.food.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { Task { await save() } }.disabled(model.isSaving)
                        .accessibilityIdentifier("admin-food-save")
                }
            }
        }
        .accessibilityIdentifier("admin-food-editor")
    }

    private func number(_ title: LocalizedStringKey, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
        }
    }

    private func fetch() async {
        looking = true
        defer { looking = false }
        guard let found = try? await lookup.product(barcode: barcode) else { notFound = true; return }
        notFound = false
        name = found.name
        kcal = found.caloriesPer100g
        protein = found.proteinPer100g
        carbs = found.carbsPer100g
        fat = found.fatPer100g
        serving = found.servingGrams ?? 0
    }

    private func save() async {
        if await model.saveFood(food) {
            onChanged()
            dismiss()
        }
    }
}

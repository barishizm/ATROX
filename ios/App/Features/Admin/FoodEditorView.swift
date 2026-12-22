import DataKit
import DesignSystem
import SwiftUI

/// Admin-only form that corrects a product's nutrition per 100 g by barcode (and optionally a common food).
/// Scan or type a barcode, start from the values users see today, and compare the correction against them live.
struct FoodEditorView: View {
    let remote: any ContentRemote
    let store: ContentStore?
    let lookup: any PackagedFoodService
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: AdminSaveModel
    @State private var values: Values
    @State private var original: Values
    /// What users see for this barcode today (a curated correction, else Open Food Facts).
    @State private var source: PackagedFood?
    @State private var looking = false
    @State private var notFound = false
    @State private var scanning = false
    @State private var confirmDiscard = false
    @FocusState private var barcodeFocused: Bool

    /// Everything the form edits, compared for unsaved changes.
    private struct Values: Equatable {
        var barcode = ""
        var commonId = ""
        var name = ""
        var kcal = 0.0
        var protein = 0.0
        var carbs = 0.0
        var fat = 0.0
        var serving = 0.0

        init(_ food: PackagedFood? = nil) {
            guard let food else { return }
            barcode = food.barcode
            name = food.name
            kcal = food.caloriesPer100g
            protein = food.proteinPer100g
            carbs = food.carbsPer100g
            fat = food.fatPer100g
            serving = food.servingGrams ?? 0
        }
    }

    init(
        prefill: PackagedFood? = nil, remote: any ContentRemote, store: ContentStore?, lookup: any PackagedFoodService,
        onChanged: @escaping () -> Void
    ) {
        self.remote = remote
        self.store = store
        self.lookup = lookup
        self.onChanged = onChanged
        _model = State(initialValue: AdminSaveModel(remote: remote, store: store))
        _values = State(initialValue: Values(prefill))
        _original = State(initialValue: Values(prefill))
        _source = State(initialValue: prefill)
    }

    private var food: CuratedFood {
        CuratedFood(
            barcode: values.barcode.isEmpty ? nil : values.barcode, commonId: values.commonId.isEmpty ? nil : values.commonId,
            name: values.name, kcalPer100g: values.kcal, proteinPer100g: values.protein, carbsPer100g: values.carbs,
            fatPer100g: values.fat, servingGrams: values.serving > 0 ? values.serving : nil
        )
    }

    private var isDirty: Bool { values != original }

    var body: some View {
        NavigationStack {
            Form {
                Section { barcodeCard }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                Section {
                    AdminMacroPreview(title: "admin.food.values", kcal: values.kcal, protein: values.protein, carbs: values.carbs, fat: values.fat) {
                        values.kcal = $0
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if let source, hasChanges(from: source) { comparison(source) }
                valuesSection
                Section("admin.food.key") {
                    TextField("admin.food.commonId", text: $values.commonId).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section { AdminIssueBanner(issue: food.validationIssue) }
                if let failure = model.failure { Section { AdminFailureText(failure: failure) } }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("admin.food.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .confirmationDialog("admin.discard.confirm", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("admin.discard", role: .destructive) { dismiss() }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScanBarcodeView(service: lookup, onFound: { found in
                    scanning = false
                    apply(found)
                }, onClose: { scanning = false })
            }
        }
        .interactiveDismissDisabled(isDirty)
        .accessibilityIdentifier("admin-food-editor")
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("common.cancel") { if isDirty { confirmDiscard = true } else { dismiss() } }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .confirmationAction) {
            Button {
                Task { await save() }
            } label: {
                if model.isSaving { ProgressView() } else { Text("common.save").bold() }
            }
            .disabled(model.isSaving)
            .accessibilityIdentifier("admin-food-save")
        }
        .sharedBackgroundVisibility(.hidden)
    }

    // MARK: Barcode

    private var barcodeCard: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "barcode")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(DSColor.accent)
                    .frame(width: 48, height: 48)
                    .background(DSColor.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("admin.food.barcode").dsOverline()
                    TextField("admin.food.barcode.placeholder", text: $values.barcode)
                        .keyboardType(.numberPad)
                        .font(.system(.title3, design: .monospaced, weight: .semibold))
                        .focused($barcodeFocused)
                        .onChange(of: values.barcode) { _, new in
                            let digits = String(new.filter(\.isNumber).prefix(14))
                            if digits != new { values.barcode = digits }
                            notFound = false
                        }
                        .accessibilityIdentifier("admin-food-barcode")
                }
            }
            HStack(spacing: Spacing.sm) {
                SecondaryButton("admin.food.scan", systemImage: "barcode.viewfinder") { scanning = true }
                    .accessibilityIdentifier("admin-food-scan")
                PrimaryButton("admin.food.lookup", systemImage: "arrow.down.circle", isLoading: looking) { Task { await fetch() } }
                    .disabled(looking || !OpenFoodFacts.isValidBarcode(values.barcode))
                    .opacity(looking || !OpenFoodFacts.isValidBarcode(values.barcode) ? 0.5 : 1)
                    .accessibilityIdentifier("admin-food-lookup")
            }
            status
        }
        .padding(Spacing.md)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .dsAnimation(DSMotion.move, value: looking)
        .dsAnimation(DSMotion.move, value: notFound)
    }

    @ViewBuilder private var status: some View {
        if looking {
            HStack(spacing: Spacing.sm) {
                ProgressView()
                Text("admin.food.looking").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        } else if notFound {
            Label("admin.food.notFound", systemImage: "questionmark.circle")
                .font(DSFont.footnote).foregroundStyle(DSColor.warning)
        } else if let source {
            Label {
                Text(verbatim: [source.name, source.brand].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .lineLimit(2)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DSColor.success)
            }
            .font(DSFont.footnote)
            .foregroundStyle(DSColor.textSecondary)
        } else {
            Text("admin.food.hint").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
    }

    // MARK: Values

    private var valuesSection: some View {
        Section {
            TextField("admin.food.name", text: $values.name).font(DSFont.headline)
            AdminNumberRow(title: "admin.food.kcal", value: $values.kcal, unit: "admin.unit.kcal", step: 5, range: 0...900)
            AdminNumberRow(title: "admin.food.protein", value: $values.protein, unit: "admin.unit.g", range: 0...100)
            AdminNumberRow(title: "admin.food.carbs", value: $values.carbs, unit: "admin.unit.g", range: 0...100)
            AdminNumberRow(title: "admin.food.fat", value: $values.fat, unit: "admin.unit.g", range: 0...100)
            AdminNumberRow(title: "admin.food.serving", value: $values.serving, unit: "admin.unit.g", step: 5, range: 0...5000)
        } footer: {
            if values.serving > 0 {
                Text("admin.food.perServing \(Int(values.serving.rounded())) \(Int((values.kcal * values.serving / 100).rounded()))")
            }
        }
    }

    private func hasChanges(from source: PackagedFood) -> Bool {
        source.caloriesPer100g != values.kcal || source.proteinPer100g != values.protein
            || source.carbsPer100g != values.carbs || source.fatPer100g != values.fat
    }

    /// Today's values next to the correction, so the change is checked before it reaches every user.
    private func comparison(_ source: PackagedFood) -> some View {
        Section {
            compareRow("admin.food.kcal", was: source.caloriesPer100g, now: values.kcal)
            compareRow("admin.food.protein", was: source.proteinPer100g, now: values.protein)
            compareRow("admin.food.carbs", was: source.carbsPer100g, now: values.carbs)
            compareRow("admin.food.fat", was: source.fatPer100g, now: values.fat)
        } header: {
            Text("admin.food.compare")
        }
        .transition(.opacity)
    }

    private func compareRow(_ title: LocalizedStringKey, was: Double, now: Double) -> some View {
        let changed = abs(was - now) >= 0.05
        return HStack(spacing: Spacing.sm) {
            Text(title).foregroundStyle(DSColor.textSecondary)
            Spacer()
            Text(verbatim: was.formatted(.number.precision(.fractionLength(0...1))))
                .strikethrough(changed, color: DSColor.textTertiary)
                .foregroundStyle(DSColor.textTertiary)
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            Text(verbatim: now.formatted(.number.precision(.fractionLength(0...1))))
                .foregroundStyle(changed ? DSColor.accent : DSColor.textPrimary)
                .fontWeight(changed ? .bold : .regular)
        }
        .font(DSFont.numericSmall)
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    private func apply(_ found: PackagedFood) {
        withMotion(DSMotion.move) {
            let commonId = values.commonId
            values = Values(found)
            values.commonId = commonId
            // Fetched values are a starting point, not an edit: only changes made after this count as unsaved.
            original = values
            source = found
            notFound = false
        }
        Haptics.play(.success)
    }

    private func fetch() async {
        barcodeFocused = false
        looking = true
        defer { looking = false }
        guard let found = try? await lookup.product(barcode: values.barcode) else {
            notFound = true
            Haptics.play(.warning)
            return
        }
        apply(found)
    }

    private func save() async {
        if await model.saveFood(food) {
            Haptics.play(.success)
            onChanged()
            dismiss()
        } else {
            Haptics.play(.error)
        }
    }
}

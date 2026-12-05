import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// Admin-only recipe form. The server enforces who may save; this screen is only reachable for admins.
struct RecipeEditorView: View {
    let existing: Recipe?
    let remote: any ContentRemote
    let store: ContentStore?
    /// Called after a successful save or delete so the caller can leave a page that no longer matches.
    let onChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RecipeDraft
    @State private var model: AdminSaveModel
    @State private var pickedItem: PhotosPickerItem?
    @State private var photo: Data?
    @State private var confirmDelete = false

    init(existing: Recipe?, remote: any ContentRemote, store: ContentStore?, onChanged: @escaping () -> Void) {
        self.existing = existing
        self.remote = remote
        self.store = store
        self.onChanged = onChanged
        _draft = State(initialValue: existing.map(RecipeDraft.init) ?? RecipeDraft())
        _model = State(initialValue: AdminSaveModel(remote: remote, store: store))
    }

    var body: some View {
        NavigationStack {
            Form {
                basics
                nutrition
                ingredients
                textSection("admin.recipe.english", text: $draft.en)
                textSection("admin.recipe.turkish", text: $draft.tr)
                photoSection
                if let failure = model.failure { Section { AdminFailureText(failure: failure) } }
                if existing != nil {
                    Section { Button("admin.recipe.delete", role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(existing == nil ? "admin.recipe.new" : "admin.recipe.edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("common.save") { Task { await save() } }.disabled(model.isSaving)
                        .accessibilityIdentifier("admin-recipe-save")
                }
            }
            .confirmationDialog("admin.recipe.delete.confirm", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("admin.recipe.delete", role: .destructive) { Task { await delete() } }
            }
            .onChange(of: pickedItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                    photo = AdminSaveModel.jpeg(from: data)
                }
            }
        }
        .accessibilityIdentifier("admin-recipe-editor")
    }

    private var basics: some View {
        Section("admin.recipe.basics") {
            TextField("admin.recipe.id", text: $draft.id).textInputAutocapitalization(.never).autocorrectionDisabled()
                .disabled(existing != nil)
            TextField("admin.recipe.cuisine", text: $draft.cuisine).textInputAutocapitalization(.characters)
            Picker("admin.recipe.course", selection: $draft.course) {
                ForEach(RecipeCourse.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
            }
            Picker("admin.recipe.difficulty", selection: $draft.difficulty) {
                ForEach(RecipeDifficulty.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
            }
            Picker("admin.recipe.diet", selection: $draft.diet) {
                ForEach(DietStyle.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
            }
            Stepper(value: $draft.activeMinutes, in: 1...600, step: 5) { Text("admin.recipe.minutes \(draft.activeMinutes)") }
            Stepper(value: $draft.servings, in: 1...24) { Text("admin.recipe.servings \(draft.servings)") }
        }
    }

    private var nutrition: some View {
        Section("admin.recipe.nutrition") {
            number("admin.recipe.kcal", $draft.kcal)
            number("admin.recipe.protein", $draft.proteinG)
            number("admin.recipe.carbs", $draft.carbsG)
            number("admin.recipe.fat", $draft.fatG)
            number("admin.recipe.grams", $draft.servingGrams)
        }
    }

    private func number(_ title: LocalizedStringKey, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
        }
    }

    private var ingredients: some View {
        Section("admin.recipe.ingredients") {
            ForEach($draft.ingredients) { $item in
                VStack(alignment: .leading) {
                    TextField("admin.recipe.ingredient.en", text: $item.nameEN)
                    TextField("admin.recipe.ingredient.tr", text: $item.nameTR)
                    number("admin.recipe.ingredient.grams", $item.grams)
                    Picker("admin.recipe.ingredient.unit", selection: $item.unit) {
                        Text("admin.recipe.ingredient.unit.none").tag(RecipeUnit?.none)
                        ForEach(RecipeUnit.allCases, id: \.self) { Text($0.pickerKey).tag(Optional($0)) }
                    }
                    // Weights come from the grams above; only other units need their own amount.
                    if let unit = item.unit, !unit.isMass { number("admin.recipe.ingredient.amount", $item.amount) }
                    TextField("admin.recipe.ingredient.detail.en", text: $item.detailEN)
                    TextField("admin.recipe.ingredient.detail.tr", text: $item.detailTR)
                }
            }
            .onDelete { draft.ingredients.remove(atOffsets: $0) }
            Button("admin.recipe.ingredient.add") { draft.ingredients.append(.init()) }
        }
    }

    private func textSection(_ title: LocalizedStringKey, text: Binding<RecipeDraft.Text>) -> some View {
        Section(title) {
            TextField("admin.recipe.name", text: text.name)
            TextField("admin.recipe.summary", text: text.summary, axis: .vertical)
            ForEach(text.steps.indices, id: \.self) { index in
                TextField("admin.recipe.step \(index + 1)", text: text.steps[index], axis: .vertical)
            }
            .onDelete { text.wrappedValue.steps.remove(atOffsets: $0) }
            Button("admin.recipe.step.add") { text.wrappedValue.steps.append("") }
            TextField("admin.recipe.tip", text: text.tip, axis: .vertical)
        }
    }

    private var photoSection: some View {
        Section("admin.recipe.photo") {
            PhotosPicker(selection: $pickedItem, matching: .images) {
                Label(photo == nil ? "admin.recipe.photo.pick" : "admin.recipe.photo.picked", systemImage: "photo")
            }
        }
    }

    private func save() async {
        if await model.saveRecipe(draft, photo: photo, currentPhotoPath: existing?.photoPath) {
            onChanged()
            dismiss()
        }
    }

    private func delete() async {
        if await model.deleteRecipe(draft) {
            onChanged()
            dismiss()
        }
    }
}

struct AdminFailureText: View {
    let failure: AdminSaveModel.Failure

    var body: some View {
        switch failure {
        case .invalid(let key): Text(LocalizedStringKey("admin.error.invalid." + key)).foregroundStyle(DSColor.error)
        case .forbidden: Text("admin.error.forbidden").foregroundStyle(DSColor.error)
        case .offline: Text("admin.error.offline").foregroundStyle(DSColor.error)
        case .rejected(let message): Text(verbatim: message).foregroundStyle(DSColor.error)
        }
    }
}

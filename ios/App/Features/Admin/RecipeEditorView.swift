import DataKit
import DesignSystem
import PhotosUI
import SwiftUI

/// Admin-only recipe form. The server enforces who may save; this screen is only reachable for admins.
/// A live card at the top shows the recipe as it will look, and what still blocks saving.
struct RecipeEditorView: View {
    let existing: Recipe?
    let remote: any ContentRemote
    let store: ContentStore?
    /// Called after a successful save or delete so the caller can leave a page that no longer matches.
    let onChanged: () -> Void

    @Environment(\.dismiss) var dismiss
    @State var draft: RecipeDraft
    @State private var original: RecipeDraft
    @State private var model: AdminSaveModel
    @State var pickedItem: PhotosPickerItem?
    @State var photo: Data?
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    /// Which language the text section edits.
    @State var language = "en"
    /// The ingredient row that is open for editing.
    @State var openIngredient: String?

    init(existing: Recipe?, remote: any ContentRemote, store: ContentStore?, onChanged: @escaping () -> Void) {
        self.existing = existing
        self.remote = remote
        self.store = store
        self.onChanged = onChanged
        let draft = existing.map(RecipeDraft.init) ?? RecipeDraft()
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        _model = State(initialValue: AdminSaveModel(remote: remote, store: store))
    }

    private var isDirty: Bool { draft != original || photo != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section { header }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                basics
                nutrition
                ingredients
                texts
                if let failure = model.failure { Section { AdminFailureText(failure: failure) } }
                if existing != nil {
                    Section {
                        Button("admin.recipe.delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(existing == nil ? "admin.recipe.new" : "admin.recipe.edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .confirmationDialog("admin.recipe.delete.confirm", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("admin.recipe.delete", role: .destructive) { Task { await delete() } }
            }
            .confirmationDialog("admin.discard.confirm", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("admin.discard", role: .destructive) { dismiss() }
            }
            .onChange(of: pickedItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                    withMotion(DSMotion.move) { photo = AdminSaveModel.jpeg(from: data) }
                }
            }
        }
        .interactiveDismissDisabled(isDirty)
        .accessibilityIdentifier("admin-recipe-editor")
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
            .accessibilityIdentifier("admin-recipe-save")
        }
        .sharedBackgroundVisibility(.hidden)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ZStack(alignment: .bottomLeading) {
                photoPreview
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(verbatim: previewName)
                        .font(DSFont.title)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    HStack(spacing: Spacing.xs) {
                        chip(Text(verbatim: draft.cuisine.isEmpty ? "INT" : draft.cuisine.uppercased()))
                        chip(Text(draft.course.titleKey))
                        chip(Text("admin.recipe.minutes.short \(draft.activeMinutes)"))
                    }
                }
                .padding(Spacing.md)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) { photoButtons }
            .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            AdminIssueBanner(issue: draft.validationIssue).padding(.horizontal, Spacing.xs)
        }
        .padding(.vertical, Spacing.xs)
    }

    private var previewName: String {
        let name = (language == "tr" && !draft.tr.name.isEmpty) ? draft.tr.name : draft.en.name
        return name.isEmpty ? String(localized: "admin.recipe.untitled") : name
    }

    @ViewBuilder private var photoPreview: some View {
        if let photo, let image = UIImage(data: photo) {
            Image(uiImage: image).resizable().scaledToFill()
        } else if let existing {
            RecipePhoto(recipe: existing, name: previewName, cornerRadius: 0)
        } else {
            ZStack {
                LinearGradient(colors: [DSColor.surfaceRaised, DSColor.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "fork.knife").font(.system(size: 48, weight: .semibold)).foregroundStyle(.white.opacity(0.25))
            }
        }
    }

    private var photoButtons: some View {
        let isPicked = photo != nil
        return HStack(spacing: Spacing.xs) {
            if photo != nil {
                Button {
                    withMotion(DSMotion.move) { photo = nil; pickedItem = nil }
                } label: {
                    Image(systemName: "arrow.uturn.backward").glassIcon()
                }
                .accessibilityLabel(Text("admin.recipe.photo.undo"))
            }
            PhotosPicker(selection: $pickedItem, matching: .images) {
                // The label is built off the main actor, so it uses a material, not the design system's glass.
                Label(isPicked ? "admin.recipe.photo.picked" : "admin.recipe.photo.pick", systemImage: "camera.fill")
                    .font(DSFont.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, Spacing.md)
                    .frame(height: 36)
                    .background(.ultraThinMaterial, in: DSButtonShape())
            }
            .accessibilityIdentifier("admin-recipe-photo")
        }
        .buttonStyle(.plain)
        .padding(Spacing.sm)
    }

    private func chip(_ text: Text) -> some View {
        text.font(DSFont.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs + 1)
            .background(.white.opacity(0.18), in: Capsule())
    }

    // MARK: Basics and nutrition

    private var basics: some View {
        Section("admin.recipe.basics") {
            TextField("admin.recipe.id", text: $draft.id).textInputAutocapitalization(.never).autocorrectionDisabled()
                .disabled(existing != nil)
                .foregroundStyle(existing == nil ? DSColor.textPrimary : DSColor.textTertiary)
            TextField("admin.recipe.cuisine", text: $draft.cuisine).textInputAutocapitalization(.characters)
            Picker("admin.recipe.course", selection: $draft.course) {
                ForEach(RecipeCourse.allCases, id: \.self) { Text($0.titleKey).tag($0) }
            }
            Picker("admin.recipe.difficulty", selection: $draft.difficulty) {
                ForEach(RecipeDifficulty.allCases, id: \.self) { Text($0.titleKey).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("admin.recipe.diet", selection: $draft.diet) {
                ForEach(DietStyle.allCases, id: \.self) { Text($0.recipeTitleKey).tag($0) }
            }
            Stepper(value: $draft.activeMinutes, in: 1...600, step: 5) {
                Label { Text("admin.recipe.minutes \(draft.activeMinutes)") } icon: { Image(systemName: "timer") }
            }
            Stepper(value: $draft.servings, in: 1...24) {
                Label { Text("admin.recipe.servings \(draft.servings)") } icon: { Image(systemName: "person.2") }
            }
        }
    }

    private var nutrition: some View {
        Section {
            AdminMacroPreview(
                title: "admin.recipe.nutrition", kcal: draft.kcal, protein: draft.proteinG, carbs: draft.carbsG, fat: draft.fatG
            ) { draft.kcal = $0 }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            AdminNumberRow(title: "admin.recipe.kcal", value: $draft.kcal, unit: "admin.unit.kcal", step: 10, range: 0...3000)
            AdminNumberRow(title: "admin.recipe.protein", value: $draft.proteinG, unit: "admin.unit.g", range: 0...300)
            AdminNumberRow(title: "admin.recipe.carbs", value: $draft.carbsG, unit: "admin.unit.g", range: 0...500)
            AdminNumberRow(title: "admin.recipe.fat", value: $draft.fatG, unit: "admin.unit.g", range: 0...300)
            AdminNumberRow(title: "admin.recipe.grams", value: $draft.servingGrams, unit: "admin.unit.g", step: 10, range: 0...3000)
        }
    }

    // MARK: Saving

    private func save() async {
        if await model.saveRecipe(draft, photo: photo, currentPhotoPath: existing?.photoPath) {
            Haptics.play(.success)
            onChanged()
            dismiss()
        } else {
            Haptics.play(.error)
        }
    }

    private func delete() async {
        if await model.deleteRecipe(draft) {
            onChanged()
            dismiss()
        }
    }
}

extension Image {
    /// A small round glass button face for icons over a photo.
    @MainActor func glassIcon() -> some View {
        font(.footnote.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .dsGlassFill(cornerRadius: Radius.lg, interactive: true)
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

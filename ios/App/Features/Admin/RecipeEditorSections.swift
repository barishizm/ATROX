import DataKit
import DesignSystem
import SwiftUI

/// The recipe editor's ingredient list and its English / Turkish text.
extension RecipeEditorView {
    // MARK: Ingredients

    var ingredients: some View {
        Section {
            ForEach($draft.ingredients) { $item in
                DisclosureGroup(isExpanded: expanded(item.id)) {
                    ingredientFields($item)
                } label: {
                    ingredientSummary(item)
                }
                .contextMenu { moveButtons(in: $draft.ingredients, id: item.id) }
            }
            .onDelete { offsets in
                withMotion(DSMotion.move) { draft.ingredients.remove(atOffsets: offsets) }
            }
            .onMove { draft.ingredients.move(fromOffsets: $0, toOffset: $1) }
            Button("admin.recipe.ingredient.add", systemImage: "plus.circle.fill") {
                let item = RecipeDraft.Ingredient()
                withMotion(DSMotion.move) {
                    draft.ingredients.append(item)
                    openIngredient = item.id
                }
            }
            .accessibilityIdentifier("admin-recipe-add-ingredient")
        } header: {
            HStack {
                Text("admin.recipe.ingredients")
                Spacer()
                Text("admin.recipe.ingredients.total \(draft.ingredients.count) \(Int(totalGrams.rounded()))")
                    .contentTransition(.numericText(value: totalGrams))
            }
        } footer: {
            Text("admin.recipe.ingredients.footer \(Int((totalGrams / Double(max(1, draft.servings))).rounded()))")
        }
    }

    private var totalGrams: Double { draft.ingredients.reduce(0) { $0 + max(0, $1.grams) } }

    private func expanded(_ id: String) -> Binding<Bool> {
        Binding(
            get: { openIngredient == id },
            set: { open in withMotion(DSMotion.move) { openIngredient = open ? id : nil } }
        )
    }

    private func ingredientSummary(_ item: RecipeDraft.Ingredient) -> some View {
        let name = language == "tr" && !item.nameTR.isEmpty ? item.nameTR : item.nameEN
        let complete = !item.nameEN.trimmingCharacters(in: .whitespaces).isEmpty && item.grams > 0
        return HStack(spacing: Spacing.sm) {
            Image(systemName: complete ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(complete ? DSColor.success : DSColor.textTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: name.isEmpty ? String(localized: "admin.recipe.ingredient.unnamed") : name)
                    .foregroundStyle(name.isEmpty ? DSColor.textTertiary : DSColor.textPrimary)
                    .lineLimit(1)
                if !item.detailEN.isEmpty || !item.detailTR.isEmpty {
                    Text(verbatim: language == "tr" && !item.detailTR.isEmpty ? item.detailTR : item.detailEN)
                        .font(DSFont.footnote)
                        .foregroundStyle(DSColor.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Spacing.xs)
            amountLabel(item)
                .font(DSFont.numericSmall)
                .foregroundStyle(DSColor.textPrimary)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xxs + 1)
                .background(DSColor.surfaceRaised, in: Capsule())
        }
    }

    /// "120 g", or the kitchen amount with its grams ("2 pcs · 120 g").
    private func amountLabel(_ item: RecipeDraft.Ingredient) -> Text {
        let grams = Int(item.grams.rounded())
        guard let unit = item.unit, !unit.isMass, item.amount > 0 else { return Text("admin.recipe.ingredient.grams.value \(grams)") }
        let measure = Text(RecipeMeasure(amount: item.amount, unit: unit).labelKey(locale: .current))
        return Text("admin.recipe.ingredient.amount.value \(measure) \(grams)")
    }

    @ViewBuilder
    private func ingredientFields(_ item: Binding<RecipeDraft.Ingredient>) -> some View {
        TextField("admin.recipe.ingredient.en", text: item.nameEN)
        TextField("admin.recipe.ingredient.tr", text: item.nameTR)
        AdminNumberRow(title: "admin.recipe.ingredient.grams", value: item.grams, unit: "admin.unit.g", step: 5)
        Picker("admin.recipe.ingredient.unit", selection: item.unit) {
            Text("admin.recipe.ingredient.unit.none").tag(RecipeUnit?.none)
            ForEach(RecipeUnit.allCases, id: \.self) { Text($0.pickerKey).tag(Optional($0)) }
        }
        // Weights come from the grams above; only other units need their own amount.
        if let unit = item.wrappedValue.unit, !unit.isMass {
            AdminNumberRow(title: "admin.recipe.ingredient.amount", value: item.amount, step: 1, range: 0...1000)
        }
        TextField("admin.recipe.ingredient.detail.en", text: item.detailEN)
        TextField("admin.recipe.ingredient.detail.tr", text: item.detailTR)
    }

    // MARK: Text

    var texts: some View {
        Section {
            Picker("admin.recipe.language", selection: $language.motion()) {
                Text("admin.recipe.language.en").tag("en")
                Text("admin.recipe.language.tr").tag("tr")
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .accessibilityIdentifier("admin-recipe-language")
            let text = language == "en" ? $draft.en : $draft.tr
            TextField("admin.recipe.name", text: text.name)
                .font(DSFont.headline)
            TextField("admin.recipe.summary", text: text.summary, axis: .vertical)
                .lineLimit(2...5)
            ForEach(text.wrappedValue.steps.indices, id: \.self) { index in
                stepRow(text, index: index)
                    .contextMenu { moveButtons(in: text.steps, index: index) }
            }
            .onDelete { offsets in withMotion(DSMotion.move) { text.wrappedValue.steps.remove(atOffsets: offsets) } }
            .onMove { text.wrappedValue.steps.move(fromOffsets: $0, toOffset: $1) }
            Button("admin.recipe.step.add", systemImage: "plus.circle.fill") {
                withMotion(DSMotion.move) { text.wrappedValue.steps.append("") }
            }
            HStack(alignment: .top, spacing: Spacing.sm) {
                Image(systemName: "lightbulb.fill").foregroundStyle(DSColor.highlight).accessibilityHidden(true)
                TextField("admin.recipe.tip", text: text.tip, axis: .vertical)
            }
        } header: {
            Text("admin.recipe.text")
        } footer: {
            if language == "tr" { Text("admin.recipe.turkish.footer") }
        }
    }

    private func stepRow(_ text: Binding<RecipeDraft.Text>, index: Int) -> some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            Text(verbatim: "\(index + 1)")
                .font(DSFont.footnote.weight(.bold))
                .foregroundStyle(DSColor.onAccent)
                .frame(width: 24, height: 24)
                .background(DSColor.accentFill, in: Circle())
                .accessibilityHidden(true)
            TextField("admin.recipe.step \(index + 1)", text: step(text, index), axis: .vertical)
        }
    }

    // MARK: Moving

    /// "Move up" / "Move down" for a row's long-press menu, so the order can change without edit mode.
    @ViewBuilder
    private func moveButtons<Element>(in list: Binding<[Element]>, index: Int) -> some View {
        if index > 0 {
            Button("admin.move.up", systemImage: "arrow.up") { move(list, from: index, by: -1) }
        }
        if index < list.wrappedValue.count - 1 {
            Button("admin.move.down", systemImage: "arrow.down") { move(list, from: index, by: 1) }
        }
    }

    private func moveButtons(in list: Binding<[RecipeDraft.Ingredient]>, id: String) -> some View {
        moveButtons(in: list, index: list.wrappedValue.firstIndex { $0.id == id } ?? 0)
    }

    private func move<Element>(_ list: Binding<[Element]>, from index: Int, by offset: Int) {
        let target = index + offset
        guard list.wrappedValue.indices.contains(index), list.wrappedValue.indices.contains(target) else { return }
        Haptics.play(.selection)
        withMotion(DSMotion.move) { list.wrappedValue.swapAt(index, target) }
    }

    /// A binding that stays safe while a row is being deleted or moved.
    private func step(_ text: Binding<RecipeDraft.Text>, _ index: Int) -> Binding<String> {
        Binding(
            get: { text.wrappedValue.steps.indices.contains(index) ? text.wrappedValue.steps[index] : "" },
            set: { value in
                guard text.wrappedValue.steps.indices.contains(index) else { return }
                text.wrappedValue.steps[index] = value
            }
        )
    }
}

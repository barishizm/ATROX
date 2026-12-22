import DataKit
import DesignSystem
import SwiftUI

/// Shown to free users who tap the camera: what photo logging does, on a real dish, then the paywall.
struct FoodProPromoView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var showsPaywall = false
    @State private var dish: Recipe?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("nutrition.promo.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text("nutrition.promo.message").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                    }
                    if let dish { example(dish) }
                    PrimaryButton("nutrition.promo.cta") { showsPaywall = true }.accessibilityIdentifier("food-promo-unlock")
                }
                .padding(Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(DSColor.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.close") { dismiss() }.accessibilityIdentifier("food-promo-close")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .task { if dish == nil { dish = RecipesModel().all.first { $0.id == "tavuk_sis_bulgur" } } }
        .sheet(isPresented: $showsPaywall) { PaywallSheet(feature: .foodAnalysisUnlimited) }
        .screenIdentifier("food-promo")
    }

    /// What a result looks like, with the numbers of a recipe in the app.
    private func example(_ dish: Recipe) -> some View {
        let name = dish.text(language: locale.language.languageCode?.identifier ?? "en").name
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            RecipePhoto(recipe: dish, name: name, cornerRadius: Radius.lg).frame(height: 220)
            Text(verbatim: name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            HStack {
                Text("nutrition.addfood.kcal \(dish.perServing.kcal)").font(DSFont.numericSmall)
                Spacer()
                MacroLine(protein: dish.perServing.proteinG, carbs: dish.perServing.carbsG, fat: dish.perServing.fatG).font(DSFont.numericSmall)
            }
            .foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

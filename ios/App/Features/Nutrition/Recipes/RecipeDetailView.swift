import DataKit
import SwiftUI

/// Placeholder until the recipe page template (Task 6).
struct RecipeDetailView: View {
    let recipe: Recipe
    let nutrition: NutritionModel
    var body: some View { Text(verbatim: recipe.id) }
}

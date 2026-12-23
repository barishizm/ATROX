import DataKit
import DesignSystem
import SwiftUI

/// The estimate of a typed or dictated meal.
struct FoodAnalyzeView: View {
    let model: FoodAnalyzeModel
    let suggestions: [FoodEntryInput]
    let onSave: (FoodEntryInput) async -> Bool
    let onSaved: () -> Void
    let onManual: () -> Void
    let onClose: () -> Void
    let onAgreeAgain: () async -> Void

    var body: some View {
        NavigationStack {
            MealEstimateView(
                model: model, suggestions: suggestions, onSave: onSave, onSaved: onSaved, onAgain: onClose, onManual: onManual, onAgreeAgain: onAgreeAgain
            )
            .navigationTitle("nutrition.analyze.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel", action: onClose) }
                .sharedBackgroundVisibility(.hidden)
            }
            .task { if model.phase == .input { await model.analyze() } }
        }
        // An estimate costs one of the day's analyses: a stray swipe must not throw it away. Cancel still does.
        .interactiveDismissDisabled(model.phase == .analyzing || model.phase == .result)
        .screenIdentifier("food-analyze")
    }
}

import DataKit
import DesignSystem
import SwiftUI

/// Full screen over the calorie tab until there is a target: the diary and the recipes in moving pictures, the permissions
/// where their use is shown, then the target itself.
struct NutritionSetupView: View {
    let model: NutritionModel
    let consent: FoodConsentModel
    let isGuest: Bool
    let onClose: () -> Void
    @State private var flow: NutritionSetupModel
    @Environment(AppContainer.self) private var container
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: NutritionModel, consent: FoodConsentModel, isGuest: Bool, onClose: @escaping () -> Void) {
        self.model = model
        self.consent = consent
        self.isGuest = isGuest
        self.onClose = onClose
        var skipped: Set<NutritionSetupModel.Step> = []
        // Estimates by the AI need an account; without one there is nothing to agree to yet.
        if isGuest || consent.state != .needed { skipped.insert(.sharing) }
        if !model.needsHealthConnect { skipped.insert(.health) }
        _flow = State(initialValue: NutritionSetupModel(
            userId: model.userId, skipped: skipped, permissions: NutritionSetupOffer.permissions(model)
        ))
    }

    var body: some View {
        ZStack {
            if let step = flow.step {
                tour(step).transition(.opacity)
            } else if let profile = model.profile {
                NutritionPlanView(model: model, profile: profile, onClose: onClose).transition(.opacity)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    // MARK: The tour

    private func tour(_ step: NutritionSetupModel.Step) -> some View {
        VStack(spacing: 0) {
            header(step)
            page(step)
                .id(step)
                .transition(pageTransition)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if step != .sharing { footer(step) }
        }
        .background {
            // The consent is a page to read, on the ground it has everywhere.
            if step == .sharing { DSColor.background.ignoresSafeArea() } else { OnboardingBackdrop(picture: .rack, extraDim: 0.82) }
        }
        .barsOnPhoto(true)
        .screenIdentifier("nutrition-setup")
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let edge: Edge = flow.isMovingForward ? .trailing : .leading
        return .asymmetric(insertion: .move(edge: edge).combined(with: .opacity), removal: .opacity)
    }

    private func header(_ step: NutritionSetupModel.Step) -> some View {
        HStack(spacing: Spacing.md) {
            // Left out, not only unseen: a glass button that is hidden can still be found by VoiceOver. Its room stays.
            Group {
                if flow.canGoBack { circle("chevron.left", "common.back", id: "setup-back") { flow.back() } } else { noButton }
            }
            GlassProgressBar(value: flow.progress)
            // A page that leads to a question of the system leads there: the answer is given in that question.
            Group {
                if flow.asks { noButton } else { circle("xmark", "common.close", id: "setup-close", action: onClose) }
            }
        }
        .disabled(flow.isAsking)
        .padding(.horizontal, Spacing.md).padding(.top, Spacing.sm)
    }

    private var noButton: some View { Color.clear.frame(width: HitTarget.minimum, height: HitTarget.minimum) }

    private func circle(_ icon: String, _ label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }
            .buttonStyle(.dsGlass(.clear, size: .icon))
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private func page(_ step: NutritionSetupModel.Step) -> some View {
        switch step {
        case .diary: SetupPage("nutrition.setup.diary.title", "nutrition.setup.diary.text") { DiaryStage() }
        case .photo:
            SetupPage("nutrition.setup.photo.title", "nutrition.setup.photo.text", note: isPro ? nil : "nutrition.setup.photo.pro") { PhotoStage() }
        case .voice:
            SetupPage("nutrition.setup.voice.title", "nutrition.setup.voice.text", note: isGuest ? "nutrition.setup.voice.account" : nil) {
                VoiceStage()
            }
        case .sharing: FoodConsentView(model: consent) { if !consent.failed { Task { await advance() } } }
        case .water:
            SetupPage("nutrition.setup.water.title", "nutrition.setup.water.text") {
                WaterStage(unit: WaterUnit(weightUnit: model.profile?.weightUnit))
            }
        case .recipes: SetupPage("nutrition.setup.recipes.title", "nutrition.setup.recipes.text") { RecipesStage() }
        case .health: SetupPage("nutrition.setup.health.title", "nutrition.setup.health.text") { HealthStage() }
        }
    }

    private var isPro: Bool { !FeatureGate.isLocked(.foodAnalysisUnlimited, isPro: container.purchases.isPro) }

    private func footer(_ step: NutritionSetupModel.Step) -> some View {
        VStack(spacing: Spacing.sm) {
            if flow.asks, let question = question(step) {
                Text(question).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("setup-question")
            }
            PrimaryButton("onboarding.continue", isLoading: flow.isAsking) { Task { await advance() } }
                .disabled(flow.isAsking)
                .accessibilityIdentifier("setup-next")
        }
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
        .frame(maxWidth: 520)
    }

    /// What the system will ask after "Continue".
    private func question(_ step: NutritionSetupModel.Step) -> LocalizedStringKey? {
        switch step {
        case .photo: "nutrition.setup.photo.ask"
        case .voice: "nutrition.setup.voice.ask"
        case .water: "nutrition.setup.water.ask"
        case .health: "nutrition.setup.health.ask"
        case .diary, .sharing, .recipes: nil
        }
    }

    /// Health may have brought a weight: the target page starts from it.
    private func advance() async { await flow.next { await model.follow() } }
}

/// A moving picture with a heading and a sentence under it. Where the text is too large for both, the words stay.
private struct SetupPage<Stage: View>: View {
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey
    private let note: LocalizedStringKey?
    private let stage: Stage

    init(_ title: LocalizedStringKey, _ text: LocalizedStringKey, note: LocalizedStringKey? = nil, @ViewBuilder stage: () -> Stage) {
        self.title = title
        self.text = text
        self.note = note
        self.stage = stage()
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: Spacing.lg) {
                stage.frame(minHeight: 220, idealHeight: 220, maxHeight: .infinity)
                    .padding(.horizontal, Spacing.lg).accessibilityHidden(true)
                words
            }
            ScrollView { words }.scrollBounceBehavior(.basedOnSize).fadesIntoFooter()
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: 520).frame(maxWidth: .infinity)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).dsHero(.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            Text(text).font(DSFont.body).foregroundStyle(DSColor.textSecondary)
            if let note { Text(note).font(DSFont.footnote).foregroundStyle(DSColor.textTertiary) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.lg)
    }
}

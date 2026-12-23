import DataKit
import DesignSystem
import SwiftUI

/// Onboarding parts 1–4 (identity, training profile, consents, first strength profile): one question per screen, progress bar on top, back button, resumable.
struct OnboardingFlowView: View {
    @Environment(AppContainer.self) private var container
    @State private var model: OnboardingViewModel?
    @State private var unavailable = false

    var body: some View {
        Group {
            if let model {
                OnboardingContent(model: model)
            } else if unavailable {
                ErrorState(message: "onboarding.unavailable")
            } else {
                LoadingState()
            }
        }
        .background(DSColor.background)
        .task {
            guard model == nil else { return }
            model = await container.makeOnboardingModel()
            unavailable = model == nil
        }
    }
}

private struct OnboardingContent: View {
    @Environment(AppContainer.self) private var container
    @Bindable var model: OnboardingViewModel
    @State private var account: AccountModel?
    @State private var isDeleting = false

    var body: some View {
        VStack(spacing: 0) {
            if model.step != .result, model.step != .lifts {
                header
            }
            ZStack {
                if model.isBlocked {
                    UnderAgeView(
                        changeDate: { model.back() }, signOut: { Task { await container.signOut() } },
                        deleteAccount: deleteAccount
                    )
                } else {
                    page
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .dsAnimation(DSMotion.move, value: model.step)
            .dsAnimation(DSMotion.move, value: model.isBlocked)
            if showsFooter {
                footer
            }
        }
        .background { OnboardingBackdrop(step: model.step) }
        .dsGlassSurfaces(false)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $isDeleting) { deletion }
        // The name field's keyboard would otherwise stay up over the following (non-text) steps.
        .onAppear(perform: finishIfDone)
        .onChange(of: model.step) {
            finishIfDone()
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }

    /// nil for a guest: there is no account, and nothing has been saved.
    private var deleteAccount: (@MainActor () -> Void)? {
        guard !container.isGuest else { return nil }
        return {
            account = container.makeAccountModel(userId: model.userId)
            isDeleting = true
        }
    }

    @ViewBuilder private var deletion: some View {
        if let account {
            NavigationStack {
                DeleteAccountView(account: account)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { isDeleting = false } } }
            }
        }
    }

    /// Without a set to score there is nothing to reveal: the app opens at once.
    private func finishIfDone() {
        if model.step == .result, model.results.isEmpty { finish() }
    }

    private func finish() {
        model.finish()
        container.root.didCompleteOnboarding()
    }

    /// The consent screens bring their own buttons.
    private var showsFooter: Bool {
        !model.isBlocked && ![.lifts, .result, .terms, .contribution].contains(model.step)
    }

    /// Glass progress bar centered on the screen; the back button floats at the leading edge.
    private var header: some View {
        ZStack {
            GlassProgressBar(value: model.progress)
                .frame(width: 190)
                .accessibilityElement()
                .accessibilityLabel("onboarding.progress")
                .accessibilityValue(Text(model.progress, format: .percent.precision(.fractionLength(0))))
            HStack {
                Button {
                    model.back()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(DSFont.headline)
                        .foregroundStyle(.white)
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .buttonStyle(PressScaleStyle())
                .opacity(model.canGoBack ? 1 : 0)
                .disabled(!model.canGoBack)
                .accessibilityLabel("onboarding.back")
                .accessibilityIdentifier("onboarding-back")
                Spacer()
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.sm)
    }

    @ViewBuilder private var page: some View {
        switch model.step {
        case .name: NameStepView(model: model)
        case .birthDate: BirthDateStepView(model: model)
        case .sex: SexStepView(model: model)
        case .units: UnitsStepView(model: model)
        case .body: BodyStepView(model: model)
        case .experience: ExperienceStepView(model: model)
        case .goal: GoalStepView(model: model)
        case .frequency: FrequencyStepView(model: model)
        case .equipment: EquipmentStepView(model: model)
        case .limitations: LimitationsStepView(model: model)
        case .terms: TermsStepView(model: model)
        case .contribution: ContributionStepView(model: model)
        case .lifts: FirstSetStepView(model: model)
        case .result: FirstScoreRevealView(model: model, finish: finish)
        }
    }

    private var footer: some View {
        VStack(spacing: Spacing.sm) {
            if model.saveFailed {
                Text("onboarding.saveError")
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.error)
                    .accessibilityIdentifier("onboarding-save-error")
            }
            PrimaryButton("onboarding.continue", isLoading: model.isSaving) {
                Task { await model.advance() }
            }
            .disabled(!model.canAdvance)
            .accessibilityIdentifier("onboarding-continue")
        }
        .padding(Spacing.lg)
        .frame(maxWidth: 520)
    }
}

/// How far the questions are, in white over the photograph.
struct GlassProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(Color.white)
                    .frame(width: max(proxy.size.height, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 5)
        .dsAnimation(DSMotion.move, value: value)
    }
}

/// The photographs behind the questions, one at a time; they cross-fade between steps and sink into black under the cards.
struct OnboardingBackdrop: View {
    /// Which of the photographs to show (0...5).
    let index: Int
    var extraDim: Double = 0
    private static let pictures: [TrainingArt] = [.full, .locker, .deadlift, .clap, .legs2, .pull]

    init(index: Int, extraDim: Double = 0) {
        self.index = index
        self.extraDim = extraDim
    }

    init(step: OnboardingStep) {
        self.init(index: Self.index(for: step), extraDim: Self.dim(for: step))
    }

    /// Pages to read or to work on, with a quieter photograph behind them.
    private static func dim(for step: OnboardingStep) -> Double {
        switch step {
        case .terms, .contribution: 0.3
        case .lifts, .result: 0.55
        default: 0
        }
    }

    private static func index(for step: OnboardingStep) -> Int {
        switch step {
        case .name, .frequency: 0
        case .birthDate, .terms: 1
        case .sex, .limitations: 2
        case .units, .equipment: 3
        case .body, .goal: 4
        case .experience, .contribution: 5
        default: 0
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.width * 1.4
            ZStack(alignment: .top) {
                Color.black
                ForEach(Self.pictures.indices, id: \.self) { position in
                    Self.pictures[position].image.resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: height)
                        .clipped()
                        // The new picture settles while it fades in.
                        .scaleEffect(position == index ? 1 : 1.06)
                        .opacity(position == index ? 1 : 0)
                }
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.45), location: 0), .init(color: .black.opacity(0.25), location: 0.25),
                        .init(color: .black.opacity(0.7), location: 0.65), .init(color: .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: height + 1)
                Color.black.opacity(extraDim)
            }
        }
        .dsAnimation(DSMotion.draw, value: index)
        .dsAnimation(DSMotion.draw, value: extraDim)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Slim determinate bar in the accent color.
struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DSColor.surfaceRaised)
                Capsule().fill(DSColor.accentFill)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 6)
        .dsAnimation(DSMotion.move, value: value)
    }
}

/// Shared page layout: title, optional subtitle, content, from the leading edge.
/// The question and its answers stand on the button, within reach of the thumb; the photograph keeps the top of the screen.
struct OnboardingPage<Content: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                        Text(title)
                            .dsHero(size: 44, weight: .black)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(DSColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle {
                            Text(subtitle).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    content
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.lg)
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

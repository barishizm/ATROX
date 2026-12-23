import DataKit
import DesignSystem
import SwiftUI

/// The first setup: one question per page, then the consents, the first score, a program made from the answers and, for
/// someone without an account, the offer to keep it all. It can be left at any point and goes on there.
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
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Bindable var model: OnboardingViewModel
    @State private var account: AccountModel?
    @State private var isDeleting = false
    @State private var showsPaywall = false
    /// The question had its answer when the page opened: there has to be a button to leave it as it is.
    @State private var arrivedAnswered: Bool
    @State private var turning: Task<Void, Never>?
    /// True for a moment after a page came up. Its button stands where the last one did: the second touch of a double tap
    /// would answer a question nobody has read, down to accepting the terms.
    @State private var isArriving = false

    init(model: OnboardingViewModel) {
        self.model = model
        _arrivedAnswered = State(initialValue: model.draft.isAnswered(model.step))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                if model.isBlocked {
                    UnderAgeView(
                        changeDate: { model.back() }, signOut: { Task { await container.signOut() } },
                        deleteAccount: deleteAccount
                    )
                } else {
                    page
                        .id(model.step)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(x: model.isMovingForward ? 48 : -48)), removal: .opacity
                        ))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if showsFooter { footer }
        }
        .allowsHitTesting(!isArriving)
        .task(id: model.step) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { isArriving = false }
        }
        .dsAnimation(DSMotion.move, value: model.step)
        .dsAnimation(DSMotion.move, value: model.isBlocked)
        .background { OnboardingBackdrop(step: model.step) }
        .dsGlassSurfaces(false)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $isDeleting) { deletion }
        .sheet(isPresented: $showsPaywall, onDismiss: { model.leave(.program) }, content: { PaywallSheet(feature: nil) })
        .onAppear(perform: finishIfDone)
        .onChange(of: model.isFinished) { finishIfDone() }
        .onChange(of: model.isBlocked, initial: true) { _, blocked in if blocked { Task { await container.eraseBlockedGuest() } } }
        .onChange(of: model.step) { _, step in
            turning?.cancel()
            isArriving = true
            arrivedAnswered = model.draft.isAnswered(step)
            // The name field's keyboard would otherwise stay up over the following (non-text) steps.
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

    private func finishIfDone() {
        guard model.isFinished else { return }
        model.finish()
        container.root.didCompleteOnboarding()
    }

    /// The answer stays on the screen for a moment, then the next question comes by itself. VoiceOver keeps the button.
    /// A page that is fading out may still take a touch: only the one in front counts.
    private func answered(_ step: OnboardingStep) {
        guard !voiceOver, model.step == step else { return }
        turning?.cancel()
        turning = Task {
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled, model.step == step else { return }
            await model.advance()
        }
    }

    /// Pro is shown once, after the program, and closes with one touch: only to someone who has a score, and never without
    /// plans to show.
    private func leaveProgram() {
        if model.overallScore == nil || container.purchases.isPro || container.purchases.products.isEmpty {
            model.leave(.program)
        } else {
            showsPaywall = true
        }
    }

    /// The other pages bring their own buttons.
    private var showsFooter: Bool {
        guard !model.isBlocked, OnboardingStep.questions.contains(model.step) else { return false }
        return !model.step.isSingleChoice || arrivedAnswered || voiceOver
    }

    private var header: some View {
        ZStack {
            if OnboardingStep.questions.contains(model.step) {
                GlassProgressBar(value: model.progress)
                    .frame(width: 190)
                    .accessibilityElement()
                    .accessibilityLabel("onboarding.progress")
                    .accessibilityValue(Text(model.progress, format: .percent.precision(.fractionLength(0))))
            }
            HStack {
                Button {
                    turning?.cancel()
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
        case .sex: SexStepView(model: model) { answered(.sex) }
        case .units, .body: BodyStepView(model: model)
        case .experience: ExperienceStepView(model: model) { answered(.experience) }
        case .goal: GoalStepView(model: model) { answered(.goal) }
        case .frequency: TrainingDaysStepView(model: model)
        case .equipment: EquipmentStepView(model: model) { answered(.equipment) }
        case .focus: FocusStepView(model: model)
        case .limitations: LimitationsStepView(model: model)
        case .terms: TermsStepView(model: model)
        case .contribution: ContributionStepView(model: model)
        case .lifts: FirstSetStepView(model: model)
        case .result: FirstScoreRevealView(model: model) { model.leave(.result) }
        case .program: FirstProgramView(model: model, done: leaveProgram)
        case .account: KeepProgressView { model.leave(.account) }
        }
    }

    private var footer: some View {
        PrimaryButton("onboarding.continue") { Task { await model.advance() } }
            .disabled(!model.canAdvance)
            .accessibilityIdentifier("onboarding-continue")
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

/// The photographs of the first setup (Higgsfield, 23 December 2026). The subject stands in the upper half, the lower half is
/// black for the words.
enum SetupPicture: String {
    case welcome = "SetupWelcome", wraps = "SetupWraps", rack = "SetupRack", phone = "SetupPhone"
}

/// The photograph behind a question; it cross-fades between steps and sinks into black under the answers.
struct OnboardingBackdrop: View {
    let picture: SetupPicture
    /// Pages to read or to work on have a quieter photograph behind them.
    var extraDim: Double = 0

    init(picture: SetupPicture, extraDim: Double = 0) {
        self.picture = picture
        self.extraDim = extraDim
    }

    init(step: OnboardingStep) {
        switch step {
        case .name, .sex: self.init(picture: .welcome)
        case .birthDate, .experience: self.init(picture: .wraps)
        case .frequency: self.init(picture: .rack)
        case .units, .body: self.init(picture: .rack, extraDim: 0.4)
        case .goal, .equipment: self.init(picture: .rack, extraDim: 0.55)
        case .focus, .limitations: self.init(picture: .rack, extraDim: 0.8)
        case .terms, .contribution: self.init(picture: .wraps, extraDim: 0.35)
        case .lifts, .result: self.init(picture: .rack, extraDim: 0.5)
        case .program: self.init(picture: .rack, extraDim: 0.65)
        case .account: self.init(picture: .phone)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color.black
                Image(picture.rawValue).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: min(proxy.size.height, proxy.size.width * 1.78), alignment: .top)
                    .clipped()
                    .id(picture)
                    // The new picture settles while it fades in.
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.06)), removal: .opacity))
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.4), location: 0), .init(color: .black.opacity(0.1), location: 0.2),
                        .init(color: .black.opacity(0.65), location: 0.55), .init(color: .black, location: 0.85),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                Color.black.opacity(extraDim)
            }
        }
        .dsAnimation(DSMotion.draw, value: picture)
        .dsAnimation(DSMotion.draw, value: extraDim)
        .ignoresSafeArea()
        .accessibilityHidden(true)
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
                QuestionLayout(height: max(0, proxy.size.height - 2 * Spacing.lg), column: 520 - 2 * Spacing.lg) {
                    VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                        Text(title)
                            .dsHero(size: 44, weight: .black)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(DSColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle {
                            Text(subtitle).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } answer: {
                    content
                }
                .multilineTextAlignment(.leading)
                .padding(Spacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .fadesIntoFooter()
        }
    }
}

extension View {
    /// What does not fit runs out softly above the buttons instead of being cut through; at the end of the page only its margin fades.
    func fadesIntoFooter() -> some View {
        mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Spacing.lg)
            }
            .ignoresSafeArea()
        }
    }
}

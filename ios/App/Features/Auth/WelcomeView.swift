import DesignSystem
import StrengthKit
import SwiftUI

/// First screen: the question the app answers, and the answer moving under the finger. The ruler scores a set of an example
/// person with the real model, so nothing on it is made up. "Start" opens the questions right away; an account comes later.
struct WelcomeView: View {
    let model: AuthFlowModel
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var tick: Int
    private let example = WelcomeExample()

    init(model: AuthFlowModel) {
        self.model = model
        _tick = State(initialValue: WelcomeExample().startTick)
    }

    var body: some View {
        let score = example.score(tick: tick)
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text("auth.welcome.title")
                        .dsHero(.title)
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    PopulationField(score: score)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: "Bench press").font(DSFont.headline).foregroundStyle(.white)
                            Spacer(minLength: Spacing.sm)
                            Text(verbatim: "\(example.label(tick: tick, locale: locale)) × \(WelcomeExample.reps)")
                                .font(DSFont.numericLarge).foregroundStyle(.white)
                                .contentTransition(.numericText(value: Double(tick)))
                                .dsAnimation(DSMotion.press, value: tick)
                        }
                        Text("auth.welcome.example \(example.bodyweight(locale: locale)) \(PopulationField.passed(score))")
                            .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                            .contentTransition(.numericText(value: score))
                            .dsAnimation(DSMotion.state, value: score)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("welcome-example")
                    }
                    RulerDial(
                        tick: $tick, in: example.scale.ticks, majorEvery: example.scale.majorEvery,
                        value: example.label(tick: tick, locale: locale)
                    ) { Int(example.scale.value($0)).formatted(.number.grouping(.never)) }
                    .padding(.horizontal, -Spacing.lg)
                    .accessibilityLabel(Text("onboarding.lifts.weight"))
                    .accessibilityIdentifier("welcome-ruler")
                    actions
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, proxy.size.height * 0.22)
                .padding(.bottom, Spacing.sm)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .background { OnboardingBackdrop(picture: .welcome) }
        .environment(\.colorScheme, .dark)
        // Outside of it, so the clock knows the light appearance it has to stand out from.
        .barsOnPhoto(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { model.clearError() }
        // A container: without it the identifier would replace the ones on the buttons inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("auth-welcome")
    }

    private var actions: some View {
        VStack(spacing: Spacing.xs) {
            PrimaryButton("auth.intro.getStarted") { container.startGuest() }
                .accessibilityIdentifier("welcome-start")
            Button { model.path.append(.methods(.signIn)) } label: {
                Text("auth.welcome.haveAccount").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("welcome-signin")
            #if DEBUG
            AuthDebugTools()
            #endif
        }
    }
}

/// Who the ruler on the first screen is about: 30 years old, 75 kg, sex left open.
struct WelcomeExample {
    static let reps = 5
    static let athlete = AthleteProfile(sex: .unspecified, bodyweightKg: 75, ageYears: 30)

    let scale: LiftScale
    private let engine: any ScoreEngine

    init(locale: Locale = .current, engine: any ScoreEngine = ModelScoreEngine()) {
        scale = LiftScale(unit: OnboardingRules.defaultUnitSystem(for: locale) == .metric ? .kilograms : .pounds)
        self.engine = engine
    }

    var startTick: Int { scale.tick(kilograms: 60) }

    func score(tick: Int) -> Double {
        let kilograms = scale.unit.kilograms(from: scale.value(tick))
        let set = LiftSet(lift: .benchPress, implement: .barbell, weightKg: kilograms, reps: Self.reps)
        return engine.estimate(set, for: Self.athlete)?.score ?? 0
    }

    func bodyweight(locale: Locale) -> String {
        let weight = scale.unit.value(fromKilograms: Self.athlete.bodyweightKg)
        return "\(weight.formatted(.number.precision(.fractionLength(0)).locale(locale))) \(scale.unit.symbol)"
    }

    func label(tick: Int, locale: Locale) -> String {
        "\(scale.value(tick).formatted(.number.precision(.fractionLength(0...1)).locale(locale))) \(scale.unit.symbol)"
    }
}

/// How to get in: Apple first (per Apple's guidelines), then Google, then e-mail. Same screen for
/// sign-up and sign-in; only the words and the e-mail destination differ.
struct AuthMethodsView: View {
    let model: AuthFlowModel
    let mode: AuthMode
    /// Shown as the first screen (no intro in front of it): offer a way over to sign-in.
    var isRoot = false
    var onCancel: (() -> Void)?
    var legal: LegalLinks = .current

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xl) {
                Text(mode == .signUp ? "auth.methods.signUp" : "auth.methods.signIn")
                    .dsHero(.number).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 216)
                actions
                if mode == .signUp { ContinueWithoutAccount(isBusy: model.isBusy) }
                LegalLinksView(links: legal)
                #if DEBUG
                if isRoot { AuthDebugTools() }
                #endif
            }
            .padding(Spacing.lg)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background(alignment: .top) {
            Color.black.overlay(alignment: .top) {
                Image((mode == .signUp ? SetupPicture.phone : .wraps).rawValue).resizable().scaledToFill().frame(maxHeight: 620, alignment: .top)
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.2), location: 0), .init(color: .black.opacity(0), location: 0.2),
                        .init(color: .black.opacity(0.85), location: 0.42), .init(color: .black, location: 0.6),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .dark)
        .barsOnPhoto(true)
        .toolbar(isRoot && onCancel == nil ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            if let onCancel {
                DSToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel", action: onCancel).accessibilityIdentifier("account-sheet-cancel")
                }
            }
        }
        .onAppear { model.clearError() }
        .screenIdentifier(mode == .signUp ? "auth-methods-signup" : "auth-methods-signin")
    }

    private var actions: some View {
        VStack(spacing: Spacing.md) {
            ProviderButtons(model: model, emailTitle: mode == .signUp ? "auth.welcome.email" : "auth.methods.emailSignIn") {
                model.path.append(mode == .signUp ? .signUp : .signIn(email: ""))
            }
            VStack(spacing: Spacing.xs) {
                Text(mode == .signUp ? "auth.methods.haveAccount" : "auth.account.noAccount").foregroundStyle(DSColor.textSecondary)
                Button(mode == .signUp ? "auth.welcome.signIn" : "auth.account.register") {
                    // From sign-up straight to the form: Apple and Google are the same buttons for both.
                    model.path.append(mode == .signUp ? .signIn(email: "") : .methods(.signUp))
                }
                .fontWeight(.semibold)
                .disabled(model.isBusy)
                .accessibilityIdentifier(mode == .signUp ? "welcome-signin" : "welcome-signup")
            }
            .font(DSFont.subheadline)
            .frame(minHeight: HitTarget.minimum)
        }
    }
}

/// Apple, Google and e-mail, with the error of the last try under them.
struct ProviderButtons: View {
    let model: AuthFlowModel
    let emailTitle: LocalizedStringKey
    let email: () -> Void

    var body: some View {
        VStack(spacing: Spacing.md) {
            AppleSignInButton { Task { await model.signInWithApple() } }
                .frame(height: HitTarget.button)
                .disabled(model.isBusy)
                .overlay { if model.busy == .apple { ProgressView().foregroundStyle(.gray) } }
                .accessibilityIdentifier("welcome-apple")
            SecondaryButton("auth.welcome.google", icon: Image("GoogleLogo"), isLoading: model.busy == .google) {
                Task { await model.signInWithGoogle() }
            }
            .disabled(model.isBusy)
            .accessibilityIdentifier("welcome-google")
            SecondaryButton(emailTitle, systemImage: "envelope.fill") { email() }
                .disabled(model.isBusy)
                .accessibilityIdentifier("welcome-email")
            if let error = model.error { AuthErrorBanner(error: error) }
        }
    }
}

#if DEBUG
/// Developer shortcuts (compiled out of Staging/Release): skip auth, open the debug menu.
private struct AuthDebugTools: View {
    @Environment(AppContainer.self) private var container
    @State private var showDebugMenu = false

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Button("auth.signin.debugContinue") { container.debugSignIn() }
                .accessibilityIdentifier("auth-debug-continue")
            Button("debug.menu.open") { showDebugMenu = true }
                .accessibilityIdentifier("auth-debug-menu")
        }
        .font(DSFont.footnote)
        .sheet(isPresented: $showDebugMenu) { DebugMenuView() }
    }
}
#endif

import DesignSystem
import SwiftUI

/// First screen: a full-bleed, swipeable three-page product intro (workouts, meals, analysis).
/// The bottom of each image melts into a dark glass blur that carries a two-line caption. Tapping anywhere
/// (or swiping) moves on, "Skip" jumps to the last page, and the last page's "Get started" opens the
/// register / log-in screen.
struct WelcomeView: View {
    let model: AuthFlowModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    private struct IntroPage: Identifiable {
        let image: String
        let caption: LocalizedStringKey
        var id: String { image }
    }

    private static let pages = [
        IntroPage(image: "IntroTracking", caption: "auth.intro.page.tracking"),
        IntroPage(image: "IntroNutrition", caption: "auth.intro.page.nutrition"),
        IntroPage(image: "IntroAnalysis", caption: "auth.intro.page.analysis")
    ]

    private var isLast: Bool { page == Self.pages.count - 1 }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ZStack {
                    ForEach(Array(Self.pages.enumerated()), id: \.element.id) { index, item in
                        // The art is drawn for ~9:19.5 with a dark filler strip at the bottom (under the caption
                        // panel), so pin it to the top: squatter screens drop filler instead of the subject.
                        Color.black
                            .overlay(alignment: .top) {
                                Image(item.image).resizable().scaledToFill()
                            }
                            .clipped()
                            .opacity(index == page ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { advance() }
                .gesture(
                    DragGesture(minimumDistance: 24).onEnded { value in
                        if value.translation.width < -40 {
                            advance()
                        } else if value.translation.width > 40 {
                            jump(to: max(page - 1, 0))
                        }
                    }
                )

                VStack(spacing: 0) {
                    HStack {
                        Spacer()
                        if !isLast {
                            Button("auth.intro.skip") { jump(to: Self.pages.count - 1) }
                                .font(DSFont.headline)
                                .foregroundStyle(.white)
                                .frame(minHeight: HitTarget.minimum)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("welcome-skip")
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.sm)
                    Spacer()
                    bottomPanel(height: proxy.size.height)
                }
            }
        }
        .background(Color.black)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { model.clearError() }
        // A container: without it the identifier would replace the ones on the buttons inside.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("auth-welcome")
    }

    /// Dark progressive blur from the lower half of the screen down, with caption, dots and the action on top.
    private func bottomPanel(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text(Self.pages[page].caption)
                // On a short screen the words would cover the picture.
                .dsHero(size: height < 700 ? 34 : 44, weight: .black)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .lineLimit(4)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(page)
                .transition(.opacity)
            pageDots
            action
            #if DEBUG
            AuthDebugTools().environment(\.colorScheme, .dark)
            #endif
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, 72)
        .padding(.bottom, Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.85), location: 0.4), .init(color: .black, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
        .dsAnimation(DSMotion.state, value: page)
    }

    private var pageDots: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(0..<Self.pages.count, id: \.self) { index in
                Capsule()
                    .fill(index == page ? Color.white : Color.white.opacity(0.35))
                    .frame(width: index == page ? 20 : 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var action: some View {
        if isLast {
            PrimaryButton("auth.intro.getStarted") { model.path.append(.account(.signUp)) }
            .accessibilityIdentifier("welcome-continue")
        } else {
            PrimaryButton("onboarding.continue") { advance() }
            .accessibilityIdentifier("welcome-next")
        }
    }

    private func advance() { jump(to: min(page + 1, Self.pages.count - 1)) }

    private func jump(to target: Int) {
        guard target != page else { return }
        if reduceMotion { page = target } else { withMotion(DSMotion.move) { page = target } }
    }
}

/// How to get in: Apple first (per Apple's guidelines), then Google, then e-mail. Same screen for
/// sign-up and sign-in; only the mascot's line and the e-mail destination differ.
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
                    .dsHero(size: 44, weight: .black).foregroundStyle(.white)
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
                (mode == .signUp ? TrainingArt.push : .pull2).image.resizable().scaledToFill().frame(maxHeight: 520, alignment: .top)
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
        .toolbar(isRoot && onCancel == nil ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            if let onCancel {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel", action: onCancel).accessibilityIdentifier("account-sheet-cancel")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .onAppear { model.clearError() }
        .screenIdentifier(mode == .signUp ? "auth-methods-signup" : "auth-methods-signin")
    }

    private var actions: some View {
        VStack(spacing: Spacing.md) {
            AppleSignInButton { Task { await model.signInWithApple() } }
                .frame(height: HitTarget.button)
                .disabled(model.isBusy)
                .overlay { if model.busy == .apple { ProgressView().tint(.gray) } }
                .accessibilityIdentifier("welcome-apple")
            SecondaryButton("auth.welcome.google", icon: Image("GoogleLogo"), isLoading: model.busy == .google) {
                Task { await model.signInWithGoogle() }
            }
            .disabled(model.isBusy)
            .accessibilityIdentifier("welcome-google")
            SecondaryButton(mode == .signUp ? "auth.welcome.email" : "auth.methods.emailSignIn", systemImage: "envelope.fill") {
                model.path.append(mode == .signUp ? .signUp : .signIn(email: ""))
            }
            .disabled(model.isBusy)
            .accessibilityIdentifier("welcome-email")
            if let error = model.error { AuthErrorBanner(error: error) }
            if mode == .signUp {
                // Sign-up is the last step of the questions; people who already have an account must not have to
                // backtrack through them, so the way over to sign-in is offered right here.
                VStack(spacing: Spacing.xs) {
                    Text("auth.methods.haveAccount").foregroundStyle(DSColor.textSecondary)
                    Button("auth.welcome.signIn") {
                        model.path.append(isRoot ? .signIn(email: "") : .methods(.signIn))
                    }
                    .fontWeight(.semibold)
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("welcome-signin")
                }
                .font(DSFont.callout)
                .frame(minHeight: HitTarget.minimum)
            }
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
        .font(DSFont.caption)
        .sheet(isPresented: $showDebugMenu) { DebugMenuView() }
    }
}
#endif

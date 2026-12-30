import DataKit
import DesignSystem
import SwiftUI

/// The page of ATROX Pro (P091): four things it adds, two plans and one key that opens Apple's own payment sheet. It stands
/// still, the figure takes the room the words leave, and it is dark in both appearances, for the light on the figure.
/// `feature` is the locked thing that brought the user here: the line under the name is about it, and it stands first below.
struct PaywallView: View {
    var feature: ProFeature?
    /// A sheet ends below the clock, which then stands on the page behind it.
    var isSheet = false
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: PaywallModel?
    @State private var showsAccountSheet = false
    /// The key comes up out of its bed once the page has opened.
    @State private var isKeyUp = false
    @State private var celebration = 0
    /// Status and navigation bar: the stage begins behind them.
    @State private var topInset: CGFloat = 0

    var body: some View {
        Group {
            if let model { page(model) } else { LoadingState() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { ConfettiBurst(trigger: celebration).ignoresSafeArea() }
        .background(DSColor.nightGround.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .barsOnPhoto(!isSheet)
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
        .navigationTitle("paywall.main.title")
        .toolbar(removing: .title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsAccountSheet) { AccountSheet() }
        .task {
            if model == nil {
                model = PaywallModel(purchases: container.purchases)
                AppAnalytics.shared.send(.paywallViewed(source: Self.analyticsSource(feature)))
            }
            await model?.load()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(450))
            isKeyUp = true
        }
        .onChange(of: container.purchases.isPro) { _, isPro in
            guard isPro else { return }
            celebration += 1
            Haptics.play(HapticMoment.goal)
        }
        .screenIdentifier("paywall")
    }

    private static func analyticsSource(_ feature: ProFeature?) -> AnalyticsEvent.PaywallSource {
        switch feature {
        case .coachUnlimited, .proactiveCoach: .coach
        case .forecast, .allReferenceGroups, .recoveryTimes: .scores
        case .fullInsightHistory: .history
        case .advancedShareCards, .foodAnalysisUnlimited: .other
        case nil: .settings
        }
    }

    // MARK: Layout

    /// All of it on one screen. Only where the reader's text is too large for that does it scroll, and then the key stays put.
    private func page(_ model: PaywallModel) -> some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                // What a phone the size of an iPhone SE has left for it.
                stage(model).frame(minHeight: 112, idealHeight: 112, maxHeight: .infinity)
                column(spacing: Spacing.md) {
                    ProBenefits(asked: feature)
                    if model.isPro {
                        membership(model)
                    } else {
                        if container.isGuest { guestNote }
                        plans(model).padding(.top, Spacing.sm)
                        key(model)
                        terms(model)
                    }
                }
                .padding(.top, Spacing.md)
                links(model)
            }
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    stage(model).frame(height: 240)
                    column(spacing: Spacing.lg) {
                        ProBenefits(asked: feature)
                        if model.isPro {
                            membership(model)
                        } else {
                            if container.isGuest { guestNote }
                            plans(model)
                            terms(model)
                        }
                    }
                    links(model)
                }
            }
            .scrollIndicators(.hidden)
            .photoScroll()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !model.isPro {
                    column(spacing: 0) { key(model) }
                        .padding(.vertical, Spacing.md)
                        .background { DSColor.nightGround.ignoresSafeArea() }
                }
            }
        }
    }

    private func column(spacing: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: spacing) { content() }
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: 560)
    }

    // MARK: Sections

    private func stage(_ model: PaywallModel) -> some View {
        VStack(spacing: Spacing.xs) {
            Text("paywall.main.title").dsHero(.title)
                .foregroundStyle(LinearGradient(
                    stops: [.init(color: .white, location: 0.6), .init(color: DSColor.highlight, location: 0.72)], startPoint: .leading, endPoint: .trailing
                ))
            Text(model.isPro ? "paywall.pro.active" : feature.map(Self.headline) ?? "paywall.headline")
                .font(DSFont.body).foregroundStyle(DSColor.textSecondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Spacing.md)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background { ProStage(isGold: model.isPro, topInset: topInset).padding(.top, -topInset) }
    }

    static func headline(for feature: ProFeature) -> LocalizedStringKey {
        switch feature {
        case .coachUnlimited: "paywall.headline.coach"
        case .proactiveCoach: "paywall.headline.proactive"
        case .forecast: "paywall.headline.forecast"
        case .recoveryTimes: "paywall.headline.recovery"
        case .fullInsightHistory: "paywall.headline.history"
        case .allReferenceGroups: "paywall.headline.groups"
        case .advancedShareCards: "paywall.headline.share"
        case .foodAnalysisUnlimited: "paywall.headline.food"
        }
    }

    /// Name, price and the line under it at the usual text size.
    private static let planHeight: CGFloat = 90

    @ViewBuilder
    private func plans(_ model: PaywallModel) -> some View {
        if model.products.isEmpty, !model.isLoadingProducts {
            Text("paywall.plans.unavailable").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: Self.planHeight)
                .accessibilityIdentifier("paywall-plans-unavailable")
        } else {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.md)) : AnyLayout(HStackLayout(spacing: Spacing.sm))
            layout {
                if model.products.isEmpty {
                    // The room the two plans will take, so nothing moves when they arrive.
                    ForEach(0..<2, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(.white.opacity(0.06)).frame(minHeight: Self.planHeight)
                    }
                } else {
                    ForEach(model.products) { product in planCard(product, model: model) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What is charged is the largest thing on the page; the yearly price per month only helps to compare (App Review 3.1.2).
    private func planCard(_ product: PurchaseProduct, model: PaywallModel) -> some View {
        let isSelected = model.selected?.id == product.id
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) { model.selectedID = product.id }
        } label: {
            VStack(spacing: 0) {
                Text(product.period == .year ? "paywall.plan.yearly" : "paywall.plan.monthly")
                    .font(DSFont.footnote.weight(.semibold)).foregroundStyle(isSelected ? DSColor.textPrimary : DSColor.textSecondary)
                Text(verbatim: product.displayPrice).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Group {
                    if product.period == .year, let equivalent = model.yearlyMonthlyEquivalent {
                        Text("paywall.plan.perMonth \(product.text(for: equivalent, locale: locale))")
                    } else {
                        Text("paywall.plan.everyMonth")
                    }
                }
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 4)
            .frame(maxWidth: .infinity, minHeight: Self.planHeight, maxHeight: .infinity)
            .background(isSelected ? .white.opacity(0.14) : .white.opacity(0.06), in: shape)
            .overlay(shape.strokeBorder(isSelected ? DSColor.accent : .white.opacity(0.14), lineWidth: isSelected ? 2 : 1))
            .overlay(alignment: .top) {
                if product.period == .year, let percent = model.yearlySavingsPercent {
                    Text("paywall.plan.save \(percent)").font(DSFont.footnote.weight(.bold)).foregroundStyle(DSColor.onHighlight)
                        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xxs)
                        .background(DSColor.highlightFill, in: Capsule())
                        .fixedSize()
                        // It lies on the edge of the card; the price below grows.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .visualEffect { view, proxy in view.offset(y: -proxy.size.height / 2) }
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(product.period == .year ? "paywall-plan-yearly" : "paywall-plan-monthly")
    }

    /// Straight to Apple's payment sheet, which is the confirmation (HIG, In-app purchase). The key stays down until it is over.
    @ViewBuilder
    private func key(_ model: PaywallModel) -> some View {
        let isUnavailable = model.products.isEmpty && !model.isLoadingProducts
        Button {
            guard !model.isBusy else { return }
            Task {
                guard !isUnavailable else { return await model.load() }
                await model.purchase()
                if let trial = model.startedTrial { await TrialReminder.schedule(trial, locale: locale) }
            }
        } label: {
            HStack(spacing: Spacing.sm) {
                if model.isPurchasing { BallsTriangle(size: 22) }
                Text(isUnavailable ? "common.retry" : model.trialDays.map { "paywall.cta.trial \($0)" } ?? "paywall.cta.subscribe")
            }
        }
        .buttonStyle(.dsKey(isHeld: !isKeyUp || model.isPurchasing, isLively: IdleMotion.isAllowed))
        .disabled(model.isRestoring || (model.selected == nil && !isUnavailable))
        .allowsHitTesting(!model.isPurchasing)
        .accessibilityIdentifier("paywall-buy")
        // Larger than this it covers what is offered.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// Price, length and renewal in a line, as App Review asks (3.1.2); the rest stands in the Terms of Use. News of the purchase
    /// takes its place.
    private func terms(_ model: PaywallModel) -> some View {
        VStack(spacing: Spacing.xxs) {
            if let message = model.message {
                Text(Self.text(for: message))
                    .foregroundStyle(message == .pending ? DSColor.textPrimary : DSColor.error)
                    .accessibilityIdentifier("paywall-message")
            } else if let product = model.selected {
                if let days = model.trialDays {
                    Text("paywall.terms.trial \(days) \(product.displayPrice) \(periodName(product))")
                    if let day = TrialPlan(product: product, now: .now)?.reminderDay { Text("paywall.terms.reminder \(day)") }
                } else {
                    Text("paywall.terms.plain \(product.displayPrice) \(periodName(product))")
                }
            }
        }
        .font(DSFont.footnote)
        .foregroundStyle(DSColor.textSecondary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("paywall-terms")
    }

    static func text(for message: PaywallModel.Message) -> LocalizedStringKey {
        switch message {
        case .purchaseFailed: "paywall.error.purchase"
        case .pending: "paywall.pending"
        case .restoreNothingFound: "paywall.restore.nothing"
        case .restoreFailed: "paywall.error.restore"
        }
    }

    private func periodName(_ product: PurchaseProduct) -> String {
        product.period == .year ? LocalizedText.text("paywall.period.year", locale: locale) : LocalizedText.text("paywall.period.month", locale: locale)
    }

    /// The coach and the photo analysis run on the server for an account; everything else opens at once.
    private var guestNote: some View {
        Button { showsAccountSheet = true } label: {
            VStack(spacing: Spacing.xxs) {
                Text("guest.paywall").foregroundStyle(DSColor.textSecondary)
                Text("guest.create").fontWeight(.semibold).foregroundStyle(DSColor.textPrimary)
            }
            .font(DSFont.footnote)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("paywall-create-account")
    }

    /// For somebody who has Pro: until when, and where it is changed.
    private func membership(_ model: PaywallModel) -> some View {
        VStack(spacing: Spacing.md) {
            VStack(spacing: Spacing.xxs) {
                if model.entitlements.isTrial { Text("paywall.pro.trial") }
                if let end = model.entitlements.expiresAt {
                    let date = end.formatted(.dateTime.day().month(.wide).year().locale(locale))
                    Text(model.entitlements.willRenew ? "paywall.pro.renews \(date)" : "paywall.pro.ends \(date)")
                }
            }
            .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
            SecondaryButton("paywall.manage") { Task { await model.manageSubscription() } }
                .accessibilityIdentifier("paywall-manage")
        }
        .padding(.top, Spacing.sm)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall-pro-state")
    }

    /// Equal shares of the line, so the row stands on the middle of the page like everything above it.
    private func links(_ model: PaywallModel) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            if !model.isPro {
                Button { Task { await model.restore() } } label: { linkLabel("paywall.restore") }
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("paywall-restore")
            }
            if let terms = LegalLinks.current.terms {
                Link(destination: terms) { linkLabel("auth.legal.terms") }.accessibilityIdentifier("paywall-terms-link")
            }
            if let privacy = LegalLinks.current.privacy {
                Link(destination: privacy) { linkLabel("auth.legal.privacy") }.accessibilityIdentifier("paywall-privacy-link")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Spacing.sm)
        .frame(maxWidth: 480)
    }

    private func linkLabel(_ title: LocalizedStringKey) -> some View {
        Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
    }
}

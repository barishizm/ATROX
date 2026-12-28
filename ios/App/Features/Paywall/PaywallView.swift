import DataKit
import DesignSystem
import SwiftUI

/// The subscription paywall (P091): value proposition, plan choice, clear renewal terms, Restore, Terms and Privacy.
/// `feature` is the locked thing that brought the user here; it only changes the headline.
struct PaywallView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var feature: ProFeature?
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var model: PaywallModel?
    @State private var showsAccountSheet = false
    /// Status and navigation bar: the photograph starts behind them.
    @State private var topInset: CGFloat = 0

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                LoadingState()
            }
        }
        .background(DSColor.background)
        .navigationTitle("paywall.main.title")
        .toolbar(removing: .title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model == nil {
                model = PaywallModel(purchases: container.purchases)
                AppAnalytics.shared.send(.paywallViewed(source: Self.analyticsSource(feature)))
            }
            await model?.load()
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

    /// Price, plans and the button stay on screen while what Pro does scrolls behind them. At the accessibility text
    /// sizes the plans would cover everything, so they join the page and only the button stays.
    private func content(_ model: PaywallModel) -> some View {
        let plansScroll = typeSize.isAccessibilitySize
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                PhotoHero(art: feature == .foodAnalysisUnlimited ? .meal : .deadlift, topInset: topInset, opening: 150, column: 528) { header }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if model.isPro {
                        proState(model)
                    } else {
                        if plansScroll { plans(model) }
                        if let trial = TrialPlan(product: model.selected, now: .now) { TrialTimeline(plan: trial) }
                    }
                    PlanComparison(asked: feature)
                    if !model.isPro {
                        if container.isGuest { guestNote }
                        terms(model)
                    }
                    footer(model)
                }
                .padding(.horizontal, Spacing.md)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .padding(.bottom, Spacing.md)
        }
        .scrollIndicators(.hidden)
        .photoScroll()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !model.isPro {
                VStack(spacing: Spacing.sm + 4) {
                    if !plansScroll { plans(model) }
                    buyButton(model)
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.md)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(alignment: .top) {
                    DSColor.background.ignoresSafeArea()
                        .overlay(alignment: .top) { Rectangle().fill(DSColor.separator).frame(height: 1) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(feature.map(Self.headline) ?? "paywall.headline").dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("paywall.subtitle").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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

    @ViewBuilder
    private func plans(_ model: PaywallModel) -> some View {
        if model.products.isEmpty {
            if model.isLoadingProducts {
                LoadingState()
            } else {
                Text("paywall.plans.unavailable").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .accessibilityIdentifier("paywall-plans-unavailable")
                SecondaryButton("common.retry", systemImage: "arrow.clockwise") { Task { await model.load() } }
            }
        } else {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.sm)) : AnyLayout(HStackLayout(spacing: Spacing.sm))
            layout {
                ForEach(model.products) { product in planCard(product, model: model) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// What is charged is the largest thing on the card; the price per month only helps to compare (App Review 3.1.2).
    private func planCard(_ product: PurchaseProduct, model: PaywallModel) -> some View {
        let isSelected = model.selected?.id == product.id
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) { model.selectedID = product.id }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(spacing: Spacing.xs) {
                    Text(product.period == .year ? "paywall.plan.yearly" : "paywall.plan.monthly")
                        .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    Spacer(minLength: Spacing.xs)
                }
                .overlay(alignment: .trailing) {
                    if product.period == .year, let percent = model.yearlySavingsPercent {
                        Text("paywall.plan.save \(percent)").font(DSFont.footnote.weight(.bold)).foregroundStyle(DSColor.onHighlight)
                            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xxs)
                            .background(DSColor.highlightFill, in: Capsule())
                            .fixedSize()
                            // On the line of the plan's name; the price below grows.
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                }
                Text(verbatim: product.displayPrice).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .minimumScaleFactor(0.7).lineLimit(1)
                Group {
                    if product.period == .year, let equivalent = model.yearlyMonthlyEquivalent {
                        Text("paywall.plan.perMonth \(product.text(for: equivalent, locale: locale))")
                    } else {
                        Text("paywall.plan.everyMonth")
                    }
                }
                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .dsSurface(shape)
            .overlay(shape.strokeBorder(isSelected ? DSColor.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(product.period == .year ? "paywall-plan-yearly" : "paywall-plan-monthly")
    }

    /// The coach and the photo analysis run on the server for an account; everything else opens at once.
    private var guestNote: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("guest.paywall").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("guest.create") { showsAccountSheet = true }
                    .font(DSFont.subheadline.weight(.semibold))
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("paywall-create-account")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showsAccountSheet) { AccountSheet() }
    }

    private func buyButton(_ model: PaywallModel) -> some View {
        VStack(spacing: Spacing.xs) {
            PrimaryButton(model.trialDays.map { "paywall.cta.trial \($0)" } ?? "paywall.cta.subscribe", isLoading: model.isBusy) {
                Task {
                    await model.purchase()
                    if let trial = model.startedTrial { await TrialReminder.schedule(trial, locale: locale) }
                }
            }
            .disabled(model.selected == nil)
            .accessibilityIdentifier("paywall-buy")
            Group {
                if let message = model.message {
                    Text(Self.text(for: message))
                        .foregroundStyle(message == .pending ? DSColor.textSecondary : DSColor.error)
                        .accessibilityIdentifier("paywall-message")
                } else if let product = model.selected {
                    if model.trialDays != nil {
                        Text("paywall.cta.then \(product.displayPrice) \(periodName(product))").foregroundStyle(DSColor.textSecondary)
                    } else {
                        Text("paywall.cta.cancel").foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
            .font(DSFont.footnote)
            .multilineTextAlignment(.center)
        }
        // Fixed under the page: larger than this it covers what is offered. The same terms stand in the page at full size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    static func text(for message: PaywallModel.Message) -> LocalizedStringKey {
        switch message {
        case .purchaseFailed: "paywall.error.purchase"
        case .pending: "paywall.pending"
        case .restoreNothingFound: "paywall.restore.nothing"
        case .restoreFailed: "paywall.error.restore"
        }
    }

    /// Renewal terms, price after the trial and the way to cancel, as App Review requires them.
    @ViewBuilder
    private func terms(_ model: PaywallModel) -> some View {
        if let product = model.selected {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if model.trialDays != nil, let days = product.trialDays {
                    Text("paywall.terms.trial \(days) \(product.displayPrice) \(periodName(product))")
                } else {
                    Text("paywall.terms.plain \(product.displayPrice) \(periodName(product))")
                }
                Text("paywall.terms.renewal")
                Text("paywall.terms.cancel")
            }
            .font(DSFont.footnote)
            .foregroundStyle(DSColor.textSecondary)
            .accessibilityIdentifier("paywall-terms")
        }
    }

    private func periodName(_ product: PurchaseProduct) -> String {
        product.period == .year ? LocalizedText.text("paywall.period.year", locale: locale) : LocalizedText.text("paywall.period.month", locale: locale)
    }

    private func proState(_ model: PaywallModel) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Label("paywall.pro.active", systemImage: "checkmark.seal.fill").font(DSFont.headline).foregroundStyle(DSColor.success)
                if model.entitlements.isTrial { Text("paywall.pro.trial").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
                if let end = model.entitlements.expiresAt {
                    Text(model.entitlements.willRenew ? "paywall.pro.renews \(end.formatted(date: .abbreviated, time: .omitted))"
                         : "paywall.pro.ends \(end.formatted(date: .abbreviated, time: .omitted))")
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
                Button("paywall.manage") { Task { await model.manageSubscription() } }
                    .accessibilityIdentifier("paywall-manage")
            }
        }
        .accessibilityIdentifier("paywall-pro-state")
    }

    private func footer(_ model: PaywallModel) -> some View {
        VStack(spacing: Spacing.sm) {
            if !model.isPro {
                Button("paywall.restore") { Task { await model.restore() } }
                    .disabled(model.isBusy)
                    .accessibilityIdentifier("paywall-restore")
            }
            HStack(spacing: Spacing.lg) {
                if let terms = LegalLinks.current.terms { Link("auth.legal.terms", destination: terms).accessibilityIdentifier("paywall-terms-link") }
                if let privacy = LegalLinks.current.privacy { Link("auth.legal.privacy", destination: privacy).accessibilityIdentifier("paywall-privacy-link") }
            }
            .font(DSFont.footnote)
        }
        .frame(maxWidth: .infinity)
    }
}

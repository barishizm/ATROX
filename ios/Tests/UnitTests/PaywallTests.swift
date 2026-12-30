import CoreGraphics
import Foundation
import StrengthKit
import Testing

@testable import ATROX

private final class NoCache: EntitlementCache, @unchecked Sendable {
    func load(userId: UUID) -> ProEntitlement? { nil }
    func save(_ entitlement: ProEntitlement, userId: UUID) {}
    func clear(userId: UUID) {}
}

struct FeatureGateTests {
    @Test func freeUsersAreLockedOutOfEveryProFeature() {
        for feature in ProFeature.allCases {
            #expect(FeatureGate.isLocked(feature, isPro: false), "\(feature)")
            #expect(!FeatureGate.isLocked(feature, isPro: true), "\(feature)")
        }
    }

    @Test func gymGroupStaysFreeOthersArePro() {
        #expect(!FeatureGate.isLocked(population: .gym, isPro: false))
        #expect(FeatureGate.isLocked(population: .general, isPro: false))
        #expect(FeatureGate.isLocked(population: .competitor, isPro: false))
        for group in ReferencePopulation.allCases { #expect(!FeatureGate.isLocked(population: group, isPro: true)) }
    }

    @Test func insightHistoryCutoffAppliesToFreeOnly() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(FeatureGate.insightHistoryCutoff(now: now, isPro: true) == nil)
        let cutoff = FeatureGate.insightHistoryCutoff(now: now, isPro: false)
        #expect(cutoff.map { now.timeIntervalSince($0) } == Double(FeatureGate.freeInsightHistoryDays) * 86_400)
    }
}

@MainActor
struct PaywallModelTests {
    let user = UUID()

    // swiftlint:disable:next large_tuple
    private func make(store: FakeStoreClient = FakeStoreClient()) -> (PaywallModel, PurchaseService, FakeStoreClient) {
        let service = PurchaseService(store: store, entitlements: Entitlements(cache: NoCache()))
        return (PaywallModel(purchases: service), service, store)
    }

    @Test func yearlyIsPreselectedWithMonthlyEquivalentAndSaving() async {
        let (model, _, _) = make()
        await model.load()
        #expect(model.selected?.id == ProProduct.yearly)
        let monthly = model.yearlyMonthlyEquivalent.map { NSDecimalNumber(decimal: $0).doubleValue }
        #expect(monthly.map { abs($0 - 39.99 / 12) < 0.0001 } == true)
        // 12 × 9.99 = 119.88 → 39.99 saves about two thirds.
        #expect(model.yearlySavingsPercent == 67)
    }

    @Test func savingsArePureAndNilWhenNotASaving() {
        #expect(PaywallModel.savingsPercent(yearly: 60, monthly: 10) == 50)
        #expect(PaywallModel.savingsPercent(yearly: 120, monthly: 10) == nil)
        #expect(PaywallModel.savingsPercent(yearly: 130, monthly: 10) == nil)
        #expect(PaywallModel.savingsPercent(yearly: 0, monthly: 10) == nil)
    }

    @Test func trialShowsOnlyForAnEligiblePlan() async {
        let (model, _, _) = make()
        await model.load()
        #expect(model.trialDays == 7)
        model.selectedID = ProProduct.monthly
        #expect(model.trialDays == nil)
    }

    @Test func purchaseUnlocksProAtOnce() async {
        let (model, service, _) = make()
        await service.start(userId: user)
        await model.load()
        #expect(!model.isPro)
        await model.purchase()
        #expect(model.isPro)
        #expect(model.message == nil)
    }

    @Test func pendingPurchaseExplainsAndStaysFree() async {
        let (model, service, store) = make()
        await service.start(userId: user)
        store.setPurchaseResult(.pending)
        await model.purchase()
        #expect(model.message == .pending)
        #expect(!model.isPro)
    }

    @Test func cancelledPurchaseIsSilent() async {
        let (model, service, store) = make()
        await service.start(userId: user)
        store.setPurchaseResult(.cancelled)
        await model.purchase()
        #expect(model.message == nil)
    }

    @Test func failedPurchaseShowsAnError() async {
        let (model, _, _) = make()  // not signed in: purchase throws
        await model.load()
        await model.purchase()
        #expect(model.message == .purchaseFailed)
    }

    @Test func restoreWithoutSubscriptionSaysSo() async {
        let (model, service, _) = make()
        await service.start(userId: user)
        await model.restore()
        #expect(model.message == .restoreNothingFound)
        #expect(!model.isRestoring)
    }

    @Test func restoreBringsProBack() async {
        let (model, service, store) = make()
        await service.start(userId: user)
        let token = AppAccountToken.make(for: user)
        store.setRecords([SubscriptionRecord(
            productID: ProProduct.yearly, state: .subscribed, expirationDate: Date().addingTimeInterval(86_400 * 300),
            gracePeriodExpirationDate: nil, isTrial: false, willRenew: true, appAccountToken: token
        )])
        await model.restore()
        #expect(model.isPro)
        #expect(model.message == nil)
    }

    #if DEBUG
    /// `-debug-not-pro` opens the page that sells Pro although there is a subscription, until something is bought.
    @Test func theBuyingPageCanBeLookedAtWithASubscription() async {
        let (model, service, _) = make()
        await service.start(userId: user)
        await model.purchase()
        #expect(model.isPro)
        service.entitlements.debugHidesPro = true
        #expect(!model.isPro)
        await model.purchase()
        #expect(model.isPro)
    }
    #endif
}

@MainActor
struct ProPageLayoutTests {
    @Test func whatWasLockedStandsFirstAndThereAreAlwaysFour() {
        for feature in ProFeature.allCases {
            let shown = ProBenefits.features(asked: feature)
            #expect(shown.first == feature)
            #expect(shown.count == ProBenefits.count)
            #expect(Set(shown).count == shown.count, "\(feature)")
        }
        #expect(ProBenefits.features(asked: nil).count == ProBenefits.count)
    }

    /// The figure grows with the stage and never leaves the page: an iPhone SE, an iPhone, the largest one, an open Duo.
    @Test func theFigureKeepsToThePage() {
        for page in [CGSize(width: 375, height: 220), CGSize(width: 390, height: 420), CGSize(width: 440, height: 560), CGSize(width: 845, height: 250)] {
            let width = ProStage.figureWidth(in: page, topInset: 97)
            #expect(width <= page.width * 0.95)
            #expect(width >= min(page.width, 400) * 0.6 - 0.001)
            #expect(ProStage.figureWidth(in: CGSize(width: page.width, height: page.height + 60), topInset: 97) >= width)
        }
    }
}

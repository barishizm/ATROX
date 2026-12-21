#if DEBUG
import Foundation
import Testing

@testable import ATROX

@MainActor
struct DebugProSwitchTests {
    @Test func theSwitchOpensAndClosesProAndIsRemembered() {
        let proSwitch = DebugProSwitch(suiteName: "debug-pro-\(UUID().uuidString)")
        let container = AppContainer(sessionService: PlaceholderSessionService())
        container.debugProSwitch = proSwitch
        #expect(!container.purchases.isPro)

        container.setDebugPro(true)
        #expect(container.purchases.isPro)
        #expect(!FeatureGate.isLocked(.forecast, isPro: container.purchases.isPro))
        #expect(proSwitch.isOn)

        container.setDebugPro(false)
        #expect(!container.purchases.isPro)
        #expect(!proSwitch.isOn)
    }

    @Test func withoutTheSwitchNothingIsForced() {
        let container = AppContainer(sessionService: PlaceholderSessionService())
        #expect(container.debugProSwitch == nil)
        #expect(!container.purchases.entitlements.debugForcesPro)
        #expect(!container.purchases.isPro)
    }
}
#endif

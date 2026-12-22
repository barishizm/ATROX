import DataKit
import Foundation
import Testing

@testable import ATROX

@MainActor
@Suite struct ScoreCenterStartTests {
    /// Launch starts the first calculation; a tab opened meanwhile must not get a center that knows nothing yet.
    @Test func whoeverAsksDuringTheFirstCalculationGetsItsResult() async throws {
        let container = AppContainer(sessionService: PlaceholderSessionService(), modelContainer: try DataStore.inMemory())
        container.debugSignIn()
        async let launch = container.scoreCenter()
        await Task.yield()
        let opened = try #require(await container.scoreCenter())
        #expect(opened.overview != nil || opened.unavailable != nil, "the calculation has been through")
        #expect(await launch === opened)
    }
}

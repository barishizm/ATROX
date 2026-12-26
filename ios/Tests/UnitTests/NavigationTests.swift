import Foundation
import Testing

@testable import ATROX

@MainActor
struct NavigationTests {
    @Test func routerPushPopAndReset() {
        let router = TabRouter<WorkoutRoute>()
        router.push(.exerciseLibrary)
        router.push(.history)
        #expect(router.path.count == 2)
        router.pop()
        #expect(router.path == [.exerciseLibrary])
        router.popToRoot()
        #expect(router.path.isEmpty)
        router.pop()  // popping an empty stack is a no-op
        #expect(router.path.isEmpty)
    }

    @Test func fiveTabsInOrder() {
        #expect(AppTab.allCases == [.nutrition, .workout, .analysis, .coach, .profile])
    }

    @Test func theAppOpensOnTheDiary() {
        #expect(AppTab.start(arguments: [:]) == .nutrition)
        #expect(AppTab.start(arguments: ["shell.tab": "workout"]) == .workout)
    }

    @Test func everyLogCategoryHasALogger() {
        for category in LogCategory.allCases {
            #expect(Log.logger(for: category).category == category)
        }
        #expect(LogCategory.allCases.map(\.rawValue) == ["app", "data", "sync", "score", "coach", "purchase"])
    }
}

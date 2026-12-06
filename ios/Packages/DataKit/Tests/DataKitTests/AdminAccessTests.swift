@testable import DataKit
import Foundation
import Testing

struct AdminAccessTests {
    private let alice = UUID()
    private let bob = UUID()

    @Test func anotherAccountNeverInheritsTheAnswer() {
        let alicesAnswer = AdminAccess(isAdmin: true, userId: alice)
        #expect(alicesAnswer.keeping(user: bob) == .none)
        #expect(!alicesAnswer.keeping(user: bob).answered(nil, for: bob, currentUser: bob).isAdmin)
        #expect(alicesAnswer.answered(nil, for: bob, currentUser: bob) == .none)
        #expect(alicesAnswer.answered(false, for: bob, currentUser: bob) == AdminAccess(isAdmin: false, userId: bob))
    }

    @Test func failedCheckKeepsTheSameAccountsAnswer() {
        let answer = AdminAccess(isAdmin: true, userId: alice)
        #expect(answer.keeping(user: alice) == answer)
        #expect(answer.answered(nil, for: alice, currentUser: alice) == answer)
        #expect(answer.answered(false, for: alice, currentUser: alice).isAdmin == false)
    }

    @Test func noAccountIsNeverAdmin() {
        let answer = AdminAccess(isAdmin: true, userId: alice)
        #expect(answer.keeping(user: nil) == .none)
        #expect(answer.answered(true, for: nil, currentUser: nil) == .none)
    }

    @Test func answerForAnEndedOrSwitchedSessionIsDropped() {
        #expect(AdminAccess.none.answered(true, for: alice, currentUser: nil) == .none)
        #expect(AdminAccess.none.answered(true, for: alice, currentUser: bob) == .none)
        #expect(AdminAccess.none.answered(true, for: alice, currentUser: alice) == AdminAccess(isAdmin: true, userId: alice))
    }
}

@testable import DesignSystem
import Foundation
import Testing

@Suite("Turning logo")
struct LogoSpinnerTests {
    @Test func aTurnStartsAndEndsUpright() {
        #expect(LogoSpinner.eased(0) == 0)
        #expect(abs(LogoSpinner.eased(1) - 1) < 1e-9)
        #expect(LogoSpinner.progress(at: LogoSpinner.turn * 5) < 1e-9 || LogoSpinner.progress(at: LogoSpinner.turn * 5) > 1 - 1e-9)
    }

    @Test func itNeverTurnsBack() {
        let steps = (0...200).map { LogoSpinner.eased(Double($0) / 200) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 < $1 })
    }
}

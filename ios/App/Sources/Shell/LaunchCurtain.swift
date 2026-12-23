import DesignSystem
import Observation
import SwiftUI

/// Says when the first page has something to show.
@MainActor
@Observable
final class LaunchGate {
    private(set) var isOpen = false
    func open() { isOpen = true }
}

/// Goes on where the launch screen ends: the same mascot in the same place, until the first page is drawn. It then hops
/// towards the user and the app stands behind it, instead of an empty screen in between.
struct LaunchCurtain: View {
    /// The session is known, so a page is being built.
    let hasRoot: Bool
    /// Only the tabs load something before they can be drawn; the welcome and the setup are there at once.
    let waitsForPage: Bool
    let gate: LaunchGate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLeaving = false
    @State private var isGone = false

    private static let longestWait: Duration = .milliseconds(1200)

    var body: some View {
        ZStack {
            if !isGone {
                Color("LaunchBackground").opacity(isLeaving ? 0 : 1)
                Image("LaunchMascot")
                    .scaleEffect(isLeaving && !reduceMotion ? 1.5 : 1)
                    .offset(y: isLeaving && !reduceMotion ? -60 : 0)
                    .opacity(isLeaving ? 0 : 1)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: hasRoot) {
            guard hasRoot, !isGone else { return }
            if waitsForPage {
                let deadline = ContinuousClock.now + Self.longestWait
                while !gate.isOpen, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(30)) }
            }
            guard !Task.isCancelled else { return }
            withMotion(DSMotion.move) { isLeaving = true }
            try? await Task.sleep(for: .milliseconds(400))
            isGone = true
        }
    }
}

extension View {
    /// The first page of a tab is drawn: the curtain can go.
    func opensLaunchGate() -> some View { modifier(LaunchGateOpener()) }
}

private struct LaunchGateOpener: ViewModifier {
    @Environment(LaunchGate.self) private var gate: LaunchGate?
    func body(content: Content) -> some View { content.onAppear { gate?.open() } }
}

import DataKit
import DesignSystem
import Foundation
import Observation
import SwiftUI

/// The first visit to the calorie tab: what it can do, each permission where its use is shown, and the target at the end.
/// Left halfway, it goes on where it was left.
@MainActor
@Observable
final class NutritionSetupModel {
    /// In the order they come. `sharing` is the consent for estimates by the AI, with its own two answers.
    enum Step: String, CaseIterable { case diary, photo, voice, sharing, water, recipes, health }

    let steps: [Step]
    /// Nil once the tour is over and only the target is left.
    private(set) var step: Step?
    private(set) var isMovingForward = true
    /// A system question is on screen, or its answer is being used.
    private(set) var isAsking = false
    /// "Continue" on this page brings up a question of the system.
    private(set) var asks = false
    private let permissions: NutritionPermissions
    private let memory: NutritionSetupMemory

    /// - Parameter skipped: pages that have nothing to ask or to say for this person.
    init(userId: UUID, skipped: Set<Step>, permissions: NutritionPermissions, defaults: UserDefaults = .device) {
        self.permissions = permissions
        memory = NutritionSetupMemory(userId: userId, defaults: defaults)
        let steps = Step.allCases.filter { !skipped.contains($0) }
        self.steps = steps
        step = Self.start(in: steps, saved: memory.saved)
        asks = step.map(permissions.needs) ?? false
    }

    /// The saved page, or the next one when it has been answered elsewhere meanwhile.
    private static func start(in steps: [Step], saved: NutritionSetupMemory.Place?) -> Step? {
        switch saved {
        case nil: return steps.first
        case .finished: return nil
        case .page(let page):
            let rest = Step.allCases.drop { $0 != page }
            return rest.first(where: steps.contains)
        }
    }

    private var index: Int? { step.flatMap(steps.firstIndex) }
    var canGoBack: Bool { (index ?? 0) > 0 }
    /// The target is the last part of the way.
    var progress: Double { Double((index ?? steps.count) + 1) / Double(steps.count + 1) }

    /// Asks what the page has to ask, then goes on, whatever the answer was.
    /// - Parameter beforeTarget: runs before the target page is made: it calculates with what Health has just brought.
    func next(beforeTarget: () async -> Void = {}) async {
        guard let index, let step, !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        if permissions.needs(step) { await permissions.ask(step) }
        let following = index + 1 < steps.count ? steps[index + 1] : nil
        if following == nil { await beforeTarget() }
        show(following, forward: true)
    }

    func back() {
        guard let index, index > 0, !isAsking else { return }
        show(steps[index - 1], forward: false)
    }

    private func show(_ next: Step?, forward: Bool) {
        isMovingForward = forward
        memory.saved = next.map { .page($0) } ?? .finished
        withMotion(DSMotion.move) {
            step = next
            asks = next.map(permissions.needs) ?? false
        }
    }
}

/// How far somebody came, on this device.
struct NutritionSetupMemory: @unchecked Sendable {
    enum Place: Equatable { case page(NutritionSetupModel.Step), finished }

    let userId: UUID
    // UserDefaults is thread-safe.
    var defaults: UserDefaults = .device

    private var key: String { "nutrition.setup.\(userId.uuidString)" }

    var saved: Place? {
        get {
            guard let raw = defaults.string(forKey: key) else { return nil }
            return raw == "finished" ? .finished : NutritionSetupModel.Step(rawValue: raw).map { .page($0) }
        }
        nonmutating set {
            switch newValue {
            case .page(let step): defaults.set(step.rawValue, forKey: key)
            case .finished: defaults.set("finished", forKey: key)
            case nil: defaults.removeObject(forKey: key)
            }
        }
    }
}

/// The system questions the calorie tab has a use for.
@MainActor
struct NutritionPermissions {
    /// Never answered yet, on a device that can do it.
    var needs: (NutritionSetupModel.Step) -> Bool
    var ask: (NutritionSetupModel.Step) async -> Void

    static func live(_ model: NutritionModel) -> NutritionPermissions {
        NutritionPermissions(
            needs: { step in
                switch step {
                case .photo: CameraModel.needsAccess
                case .voice: SpeechDictation.needsAccess
                case .water: model.canAskForWeather
                case .health: model.needsHealthConnect
                case .diary, .sharing, .recipes: false
                }
            },
            ask: { step in
                switch step {
                case .photo: _ = await CameraModel.hasAccess()
                case .voice: await SpeechDictation.requestAccess()
                case .water: await model.askForWeather()
                case .health: await model.connectHealthEnergy()
                case .diary, .sharing, .recipes: break
                }
            }
        )
    }

    #if DEBUG
    /// No system question in a UI test, except the fake Health.
    static func scripted(_ model: NutritionModel) -> NutritionPermissions {
        NutritionPermissions(
            needs: { $0 == .health && model.needsHealthConnect },
            ask: { if $0 == .health { await model.connectHealthEnergy() } }
        )
    }
    #endif
}

/// When the setup opens by itself: with no target, once each time the app is started.
@MainActor
enum NutritionSetupOffer {
    static var offered: Set<UUID> = []

    #if DEBUG
    private static let arguments = ProcessInfo.processInfo.arguments
    private static let isTest = arguments.contains { $0.hasPrefix("-uitest") }
    /// `-debug-nutrition-setup`: opens in the demo as well, with the real questions of the system.
    private static let isDemo = arguments.contains("-debug-nutrition-setup")
    static let isScripted = isTest && !isDemo
    static let isForced = isDemo || arguments.contains("-uitest-nutrition-setup")
    /// The other UI tests open the tab for something else.
    static let isSilenced = isTest && !isForced
    #else
    static let isScripted = false
    static let isForced = false
    static let isSilenced = false
    #endif

    static func permissions(_ model: NutritionModel) -> NutritionPermissions {
        #if DEBUG
        if isScripted { return .scripted(model) }
        #endif
        return .live(model)
    }
}

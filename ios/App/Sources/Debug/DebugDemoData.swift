#if DEBUG
import DataKit
import Foundation
import SwiftData

extension AppContainer {
    /// The developer "Continue" account starts with no workouts, so Analysis (Muscles, Progress, Insights) only shows
    /// its empty states. Once per debug user it gets the twelve-week demo history (`TrainingFixtures`), and only while
    /// it has almost nothing logged, so workouts the developer recorded are never buried under demo ones.
    /// Compiled out of Staging/Release; real accounts and UI tests (no `debugSessionStore`) are never touched.
    func seedDebugDemoDataIfNeeded(defaults: UserDefaults = .standard) async {
        guard let modelContainer, let saved = debugSessionStore?.load(), saved.onboardingComplete,
              let user = await currentUser(), user.id == saved.userId else { return }
        let key = "DebugSession.demoSeeded.\(user.id.uuidString)"
        guard !defaults.bool(forKey: key) else { return }
        let workouts = SwiftDataWorkoutRepository(modelContainer: modelContainer)
        let logged = (try? await workouts.finishedDates(userId: user.id).count) ?? 0
        defaults.set(true, forKey: key)
        do {
            if logged < 3 { try await TrainingFixtures.seed(modelContainer, userId: user.id) }
            try await seedDemoWeighIns(userId: user.id, modelContainer: modelContainer)
        } catch {
            Log.app.error("Debug demo history could not be written: \(error)")
            return
        }
        historyEvents.changed()
        await refreshScores()
    }

    /// Weekly weigh-ins over the same twelve weeks, easing down by about 2 kg to the latest one, so the bodyweight chart
    /// has a trend. Skipped when the account already has a weight history of its own.
    private func seedDemoWeighIns(userId: UUID, modelContainer: ModelContainer) async throws {
        let measurements = SwiftDataMeasurementRepository(modelContainer: modelContainer)
        let existing = try await measurements.all(userId: userId)
        guard existing.count < 2 else { return }
        let latestKg = existing.max { $0.input.date < $1.input.date }?.input.weightKg ?? 70
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let weeks = TrainingFixtures.weeks
        for week in 1...weeks {
            guard let date = calendar.date(byAdding: .day, value: -7 * week, to: now) else { continue }
            // Older is heavier, with a small wobble so the line is not perfectly straight.
            let wobble = [0.0, 0.3, -0.2, 0.1][week % 4]
            let kg = ((latestKg + Double(week) * 0.18 + wobble) * 10).rounded() / 10
            _ = try await measurements.add(MeasurementInput(date: date, weightKg: kg), userId: userId)
        }
    }
}
#endif

import DataKit
import Foundation

/// The weekly look back at the calculated target. It only proposes; the person answers.
extension NutritionModel {
    /// Only a calculated target has a formula to correct.
    var canCheckIn: Bool { target?.mode == .auto && record != nil }

    /// There is something to tell, and it is time to tell it.
    var checkInIsReady: Bool { checkIn?.result != nil }

    /// Reads four weeks of food only when a look back is due.
    func reloadCheckIn() async {
        guard canCheckIn, let record, EnergyCheckIn.nextDate(for: record) <= now() else { checkIn = nil; return }
        checkIn = await makeCheckIn()
    }

    func makeCheckIn() async -> EnergyCheckIn? {
        guard canCheckIn, let record, let person = profile?.input(everyday: record.basis.input.everyday) else { return nil }
        let today = calendar.startOfDay(for: now())
        guard let from = calendar.date(byAdding: .day, value: -EnergyCheckIn.windowDays, to: today),
              let eaten = try? await repository.eatenCalories(userId: userId, from: from, to: today) else { return nil }
        let weighIns = weights.map { EnergyCheckIn.WeighIn(date: $0.input.date, kg: $0.input.weightKg) }
        return EnergyCheckIn(record: record, person: person, eaten: eaten, weighIns: weighIns, today: now(), calendar: calendar)
    }

    /// `accepts`: use the new target. Either way the next look back is a week from now.
    func answer(_ look: EnergyCheckIn, accepts: Bool) async -> Bool {
        guard let record, let recordId, let diary else { return false }
        let next = record.checked(accepts ? look.result : nil, at: now())
        if accepts, next.basis.values != record.basis.values {
            guard await store(next.basis.values, mode: .auto, everyday: next.basis.input.everyday) else { return false }
        }
        guard await (try? diary.update(id: recordId, with: next.log)) != nil else {
            // Target and record belong together: the page says that nothing was saved, so nothing is.
            if target?.values != record.basis.values { _ = await store(record.basis.values, mode: .auto, everyday: record.basis.input.everyday) }
            return false
        }
        self.record = next
        checkIn = nil
        return true
    }
}

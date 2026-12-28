import DataKit
import Foundation
import Observation

/// Every exercise's best in one place, the ones just beaten first.
@MainActor
@Observable
final class RecordBookModel {
    enum Kind: String, CaseIterable, Identifiable {
        case weight, e1rm
        var id: String { rawValue }
    }

    struct Row: Identifiable, Equatable {
        /// Catalog slug, or the UUID string of the person's own exercise.
        let id: String
        let name: String
        /// "100 kg", or "12 reps" without a weight.
        let value: String
        /// "× 5" beside a weight.
        let detail: String?
        /// "+2.5 kg" over the record before; nil for a first entry.
        let gain: String?
        let date: Date
        let kind: RecordKind
        let isNew: Bool
    }

    var kind = Kind.weight
    private(set) var isLoading = true
    private(set) var failed = false
    private(set) var records: [ExerciseRecord] = []

    @ObservationIgnored private let context: HistoryContext
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var names: [String: String] = [:]

    init(context: HistoryContext, now: @escaping @Sendable () -> Date = { Date() }) {
        self.context = context
        self.now = now
    }

    /// Only exercises that still have a name are shown.
    var isEmpty: Bool { !records.contains { names[HistoryContext.id(of: $0.ref)] != nil } }

    func load() async {
        do {
            let found = try await context.records.book(userId: context.userId)
            names = await context.loadNames()
            records = found
            failed = false
        } catch {
            // What is on the page stays there.
            failed = records.isEmpty
        }
        isLoading = false
    }

    /// Latest first; an exercise that was deleted has no name and is left out.
    var rows: [Row] {
        records.compactMap(row).sorted { ($1.date, $0.name) < ($0.date, $1.name) }
    }

    /// Broken in the last weeks. A first entry beats nothing, so it is not among them.
    var new: [Row] { rows.filter(\.isNew) }
    var others: [Row] { rows.filter { !$0.isNew } }

    private func row(_ record: ExerciseRecord) -> Row? {
        let id = HistoryContext.id(of: record.ref)
        guard let name = names[id] else { return nil }
        let best = record.best
        switch kind {
        case .weight:
            let isWeighted = best.weightKg > 0
            return Row(
                id: id, name: name,
                value: isWeighted ? WeightFormat.load(kilograms: best.weightKg, unit: context.unit, locale: context.locale) : reps(best.reps),
                detail: isWeighted ? "× \(best.reps)" : nil, gain: best.gain.map { text($0, exact: true) }, date: best.date,
                kind: isWeighted ? .weight : .reps, isNew: isNew(best.date, best.gain)
            )
        case .e1rm:
            guard let e1rm = record.e1rm else { return nil }
            return Row(
                id: id, name: name, value: context.weightText(e1rm.valueKg), detail: nil, gain: e1rm.gain.map { text($0, exact: false) }, date: e1rm.date,
                kind: .e1rm, isNew: isNew(e1rm.date, e1rm.gain)
            )
        }
    }

    private func isNew(_ date: Date, _ gain: ExerciseRecord.Gain?) -> Bool {
        gain != nil && now().timeIntervalSince(date) < Double(RecordBook.newDays) * 86_400
    }

    private func reps(_ count: Int) -> String { LocalizedText.string("history.reps %lld", locale: context.locale, count) }

    /// `exact`: quarter kilos count where plates were added; an estimate has one decimal.
    private func text(_ gain: ExerciseRecord.Gain, exact: Bool) -> String {
        switch gain {
        case .weight(let kg):
            "+" + (exact ? WeightFormat.load(kilograms: kg, unit: context.unit, locale: context.locale) : context.weightText(kg))
        case .reps(let count): "+" + reps(count)
        }
    }
}

extension AppContainer {
    /// Nil when there is no user or no local store.
    func makeRecordBookModel() async -> RecordBookModel? {
        await makeHistoryContext().map { RecordBookModel(context: $0) }
    }

    /// How many exercises got a new best lately; nil while the book is empty, so nothing leads to it yet.
    func newRecordCount() async -> Int? {
        guard let model = await makeRecordBookModel() else { return nil }
        await model.load()
        return model.isEmpty ? nil : model.new.count
    }
}

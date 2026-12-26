import CoachKit
import DataKit
import Foundation
import Observation

/// One estimate: a photo or a description goes to the server, the answer is corrected, then saved as an entry.
@MainActor
@Observable
final class FoodAnalyzeModel {
    enum Source: Equatable {
        case photo(jpeg: Data, thumbnail: Data?)
        case text
    }

    enum Phase: Equatable {
        /// Waiting for the user's description (text source).
        case input
        case analyzing
        case result
        case failed(FoodAnalyzeError)
    }

    /// Below this the server's own confidence says "probably", and the row says so too.
    nonisolated static let surely = 0.5

    let source: Source
    private(set) var phase: Phase
    var mealName = ""
    /// Set from outside or picked on the page; otherwise the guess follows the estimate and the time.
    private(set) var meal: MealType
    var eatenAt: Date { didSet { if eatenAt != oldValue { knowsTime = true; guessMeal() } } }
    private(set) var items: [FoodItemDetail] = []
    var hint = ""
    var description = ""
    private(set) var notes: String?
    private(set) var remaining: Int?
    private(set) var limit: Int?
    /// A second look that did not work out; the first estimate is still there.
    private(set) var correctionError: FoodAnalyzeError?
    /// Foods the estimate was not sure of; one that was corrected is sure.
    private(set) var unsure: Set<UUID> = []
    /// The food taken out last, for putting it back.
    private(set) var removed: (item: FoodItemDetail, index: Int)?

    /// Every food as it was estimated: what its portion ruler starts from.
    private var estimates: [UUID: FoodItemDetail] = [:]
    private var ticks: [UUID: Int] = [:]
    /// Foods the person added; no estimate takes them away.
    private var added: Set<UUID> = []
    /// The name the estimate gave; another one is the person's own.
    private var estimatedName = ""
    @ObservationIgnored private let service: (any FoodAnalyzeService)?
    @ObservationIgnored private let locale: String
    @ObservationIgnored private var guesser: MealGuesser?
    @ObservationIgnored private var knowsTime = true
    /// The answer of an analysis that was given up must not replace a newer one.
    @ObservationIgnored private var run = 0

    init(source: Source, service: (any FoodAnalyzeService)?, locale: String, now: Date = Date(), calendar: Calendar = .current) {
        self.source = source
        self.service = service
        self.locale = locale
        meal = MealType.suggested(for: now, calendar: calendar)
        eatenAt = now
        phase = source == .text ? .input : .analyzing
    }

    func choose(_ meal: MealType) {
        guesser = nil
        self.meal = meal
    }

    /// - Parameter knowsTime: false when `eatenAt` only says the day.
    func guess(with guesser: MealGuesser, knowsTime: Bool) {
        self.guesser = guesser
        self.knowsTime = knowsTime
        guessMeal()
    }

    private func guessMeal() {
        guard let guesser else { return }
        let words = source == .text ? description : hint
        meal = guesser.meal(at: eatenAt, calories: items.isEmpty ? nil : totals.calories, words: words, knowsTime: knowsTime)
    }

    var foodSource: FoodSource { source == .text ? .text : .photo }

    var totals: FoodEntryInput { FoodEntryInput(eatenAt: eatenAt, meal: meal, name: mealName, source: foodSource, items: items) }

    var canSave: Bool { !items.isEmpty && !mealName.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Runs the analysis for the photo, or for the typed description.
    func analyze() async {
        guard let service else {
            phase = .failed(.unavailable)
            return
        }
        let input: FoodAnalyzeInput
        switch source {
        case .photo(let jpeg, _): input = .photo(jpeg: jpeg, hint: hint)
        case .text:
            let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text.count >= 2 else { return }
            input = .text(text)
        }
        run += 1
        let current = run
        let corrects = phase == .result
        correctionError = nil
        phase = .analyzing
        do {
            let analysis = try await service.analyze(input, locale: locale)
            guard current == run else { return }
            apply(analysis)
            phase = .result
        } catch {
            guard current == run else { return }
            let reason = error as? FoodAnalyzeError ?? .failed
            if corrects {
                correctionError = reason
                phase = .result
            } else {
                phase = .failed(reason)
            }
        }
    }

    private func apply(_ analysis: FoodAnalysis) {
        if mealName.isEmpty || mealName == estimatedName { mealName = analysis.mealName }
        estimatedName = analysis.mealName
        notes = analysis.notes
        remaining = analysis.remaining
        limit = analysis.limit
        let kept = items.filter { added.contains($0.id) }
        let keptEstimates = estimates.filter { added.contains($0.key) }
        items = []
        unsure = []
        removed = nil
        for found in analysis.items {
            let item = FoodItemDetail(
                name: found.name, grams: found.grams, calories: found.calories, proteinG: found.proteinG, carbsG: found.carbsG, fatG: found.fatG
            )
            items.append(item)
            if found.confidence < Self.surely { unsure.insert(item.id) }
        }
        estimates = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) }).merging(keptEstimates) { first, _ in first }
        ticks = ticks.filter { added.contains($0.key) }
        items += kept
        guessMeal()
    }

    // MARK: Corrections

    func scale(of id: UUID) -> PortionScale { PortionScale(grams: estimates[id]?.grams) }

    func tick(of id: UUID) -> Int { ticks[id] ?? scale(of: id).start }

    /// Always from the estimate, so going back and forth on the ruler ends at the same numbers.
    func setTick(_ tick: Int, of id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), let estimate = estimates[id] else { return }
        ticks[id] = tick
        unsure.remove(id)
        let scale = scale(of: id)
        var item = estimate.scaled(toGrams: estimate.grams * scale.factor(tick))
        item.name = items[index].name
        items[index] = item
    }

    func rename(_ id: UUID, to name: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = String(name.prefix(80))
        unsure.remove(id)
    }

    func remove(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        removed = (items.remove(at: index), index)
    }

    func putBack() {
        guard let removed else { return }
        items.insert(removed.item, at: min(removed.index, items.count))
        self.removed = nil
    }

    /// A food the estimate missed.
    func add(_ food: FoodEntryInput) {
        let item = food.items.count == 1 ? food.items[0] : FoodItemDetail(
            name: food.name, grams: food.grams ?? 100, calories: food.calories, proteinG: food.proteinG, carbsG: food.carbsG, fatG: food.fatG
        )
        let fresh = FoodItemDetail(
            name: food.name, grams: item.grams, calories: item.calories, proteinG: item.proteinG, carbsG: item.carbsG, fatG: item.fatG
        )
        estimates[fresh.id] = fresh
        added.insert(fresh.id)
        items.append(fresh)
        removed = nil
    }

    func backToInput() { if source == .text { phase = .input } }

    func makeInput() -> FoodEntryInput {
        var input = totals
        input.name = mealName.trimmingCharacters(in: .whitespaces)
        if case .photo(_, let thumbnail) = source { input.thumbnail = thumbnail }
        return input
    }
}

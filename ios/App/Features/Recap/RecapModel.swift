import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// A month or a year told in pages: which pages there are, and the words and numbers on them.
@MainActor
@Observable
final class RecapModel {
    enum Page: Hashable { case cover, days, volume, favourites, gain, muscles, score, ending }

    struct Favourite: Identifiable, Equatable {
        let id: String
        let name: String
        let sets: Int
        /// Of the most trained one.
        let share: Double
    }

    let recap: TrainingRecap
    let pages: [Page]
    let locale: Locale
    let unit: WeightUnit
    let calendar: Calendar
    let favourites: [Favourite]
    let gainName: String
    let muscles: [Muscle: Double]
    let art: TrainingArt
    private(set) var index = 0
    /// 0…1 of the page on screen.
    private(set) var progress = 0.0

    static let pageDuration = 6.0

    init(
        recap: TrainingRecap, names: [String: String], roles: [Muscle: Double], art: TrainingArt, unit: WeightUnit, locale: Locale,
        calendar: Calendar = .current
    ) {
        self.recap = recap
        self.unit = unit
        self.locale = locale
        self.calendar = calendar
        self.art = art
        muscles = roles
        let most = Double(max(recap.favourites.first?.sets ?? 1, 1))
        favourites = recap.favourites.map { .init(id: $0.exerciseId, name: names[$0.exerciseId] ?? "—", sets: $0.sets, share: Double($0.sets) / most) }
        gainName = recap.gain.flatMap { names[$0.exerciseId] } ?? "—"
        var pages: [Page] = [.cover, .days, .volume]
        if favourites.count > 1 { pages.append(.favourites) }
        if recap.gain != nil { pages.append(.gain) }
        if !roles.isEmpty { pages.append(.muscles) }
        if recap.scoreTo != nil { pages.append(.score) }
        self.pages = pages + [.ending]
    }

    var page: Page { pages[index] }
    var isLast: Bool { index == pages.count - 1 }

    // MARK: Moving

    /// Lets `seconds` pass; the last page stays.
    func tick(_ seconds: Double) {
        guard !isLast else { progress = 1; return }
        progress += seconds / Self.pageDuration
        if progress >= 1 { next() }
    }

    func next() {
        guard !isLast else { return }
        index += 1
        progress = 0
    }

    /// Back to the start of this page, or to the page before when it has hardly begun.
    func back() {
        if progress < 0.25 || isLast { index = max(index - 1, 0) }
        progress = 0
    }

    func restart() {
        index = 0
        progress = 0
    }

    // MARK: Words

    /// "2026", or "October".
    var title: String { RecapWords.title(recap.period, locale: locale) }

    var liftsWeight: Bool { recap.volumeKg > 0 }
    /// In the user's unit, whole; repetitions when no weight was moved.
    var total: Int { liftsWeight ? Int(unit.value(fromKilograms: recap.volumeKg).rounded()) : recap.repetitions }

    func totalText(_ value: Int) -> String {
        let number = value.formatted(.number.locale(locale))
        return liftsWeight ? "\(number) \(unit.symbol)" : number
    }

    var sameWeight: LiftedWeight? { liftsWeight ? LiftedWeight(kilograms: recap.volumeKg) : nil }
    var hours: Int { Int((recap.duration / 3_600).rounded()) }

    func partName(_ part: TrainingRecap.Part) -> String {
        recap.period.kind == .year
            ? part.start.formatted(.dateTime.month(.wide).locale(locale)).localizedCapitalized
            : part.start.formatted(.dateTime.day().month(.wide).locale(locale))
    }

    func partInitial(_ part: TrainingRecap.Part) -> String {
        recap.period.kind == .year
            ? part.start.formatted(.dateTime.month(.narrow).locale(locale)) : part.start.formatted(.dateTime.day().locale(locale))
    }

    func weightText(_ kg: Double) -> String { WeightFormat.string(kilograms: kg, unit: unit, locale: locale) }

    /// The three muscles that got the most work.
    var topMuscles: [String] {
        muscles.sorted { ($1.value, $0.key.rawValue) < ($0.value, $1.key.rawValue) }.prefix(3).map { $0.key.localizedName(locale: locale) }
    }

    var shareContent: ShareCardContent {
        var stats = [
            ShareCardContent.Stat(label: "share.stat.workouts", value: "\(recap.workouts)"),
            ShareCardContent.Stat(label: "recap.stat.hours", value: "\(hours)"),
        ]
        stats.append(
            recap.records > 0 ? .init(label: "share.stat.records", value: "\(recap.records)") : .init(label: "share.stat.sets", value: "\(recap.sets)")
        )
        return ShareCardContent(
            kind: .recap, title: title, headline: totalText(total),
            level: sameWeight?.string(locale: locale) ?? (liftsWeight ? nil : ShareLocalized.string("recap.reps", locale: locale)),
            stats: stats, art: art, muscles: muscles
        )
    }
}

extension AppContainer {
    func makeRecapModel(_ period: RecapPeriod) async -> RecapModel? {
        guard let modelContainer, let service = scoreService, let context = await makeHistoryContext() else { return nil }
        let stats = TrainingStats(modelContainer: modelContainer)
        let recap = await stats.recap(
            userId: context.userId, period: period, population: await service.preferredPopulation(userId: context.userId),
            estimate: await service.setEstimate(userId: context.userId)
        )
        guard !recap.isEmpty else { return nil }
        var worked: [Muscle: Double] = [:]
        for (name, sets) in recap.muscles { if let muscle = Muscle(rawValue: name) { worked[muscle] = sets } }
        let art = TrainingArt.ranking(load: recap.muscles.map { (muscles: [$0.key], amount: $0.value) }).first { $0 != .full } ?? .chalk
        return RecapModel(
            recap: recap, names: await context.loadNames(), roles: MuscleIntensities.heatmap(worked), art: art, unit: context.unit, locale: context.locale
        )
    }
}

/// Which recaps were watched: the invitation on Today goes away with the first look.
enum RecapSeen {
    private static func key(_ period: RecapPeriod) -> String { "recap.seen.\(period.id)" }
    static func contains(_ period: RecapPeriod, defaults: UserDefaults = .device) -> Bool { defaults.bool(forKey: key(period)) }
    /// The next person on this iPhone has their own year.
    static func forget(defaults: UserDefaults = .device) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("recap.seen.") { defaults.removeObject(forKey: key) }
    }
    static func insert(_ period: RecapPeriod, defaults: UserDefaults = .device) { defaults.set(true, forKey: key(period)) }
}

import DataKit
import DesignSystem
import Foundation
import Observation

/// Bringing the training log of another app: read the file, settle the exercise names, add, and take back if wanted.
@MainActor
@Observable
final class ImportModel {
    enum Phase: Equatable {
        case pick
        case reading
        case failed(ImportError)
        case review
        case adding
        case done(ImportReceipt)
    }

    /// An exercise name of the file and what it becomes.
    struct NameRow: Identifiable, Equatable {
        let name: String
        fileprivate(set) var isCertain: Bool
        /// nil: nothing fits and the muscle is not clear either, so the person has to say.
        var choice: ImportChoice?
        /// The weights in the file are both sides together, as most people write a leg press down. Only asked for
        /// exercises that count one side here.
        var isBothSides = true
        var id: String { name }
    }

    private(set) var phase: Phase = .pick
    private(set) var rows: [NameRow] = []
    /// Positions of the file's workouts that are here already.
    private var known: Set<Int> = []
    var alreadyHere: Int { known.count }
    /// The last import on this device, offered back on the first page.
    private(set) var lastReceipt: ImportReceipt?
    /// Weights of a file that does not name its unit.
    var unit: WeightUnit
    private(set) var history: ImportedHistory?

    private let userId: UUID
    private let importer: WorkoutImporter
    private let items: [ExerciseListItem]
    private let languageCode: String
    private let defaults: UserDefaults
    private let onChanged: @MainActor () async -> Void

    init(
        userId: UUID, importer: WorkoutImporter, items: [ExerciseListItem], unit: WeightUnit, languageCode: String,
        defaults: UserDefaults = .device, onChanged: @escaping @MainActor () async -> Void
    ) {
        self.userId = userId
        self.importer = importer
        self.items = items
        self.unit = unit
        self.languageCode = languageCode
        self.defaults = defaults
        self.onChanged = onChanged
        lastReceipt = defaults.data(forKey: receiptKey).flatMap { try? JSONDecoder().decode(ImportReceipt.self, from: $0) }
    }

    private var receiptKey: String { "import.last.\(userId.uuidString)" }

    // MARK: Reading

    /// Exports are a few megabytes at most; anything far bigger is another kind of file.
    nonisolated static let sizeLimit = 30_000_000

    func read(_ url: URL) async {
        phase = .reading
        let items = self.items
        let outcome = await Task.detached(priority: .userInitiated) { () -> Result<(ImportedHistory, [(String, ExerciseMatcher.Match)]), ImportError> in
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size <= Self.sizeLimit, let data = try? Data(contentsOf: url) else { return .failure(.unknownFormat) }
            do {
                let history = try ImportParser.parse(data)
                let matcher = ExerciseMatcher(items: items)
                return .success((history, history.exerciseNames.map { ($0, matcher.match($0)) }))
            } catch {
                return .failure(error as? ImportError ?? .unknownFormat)
            }
        }.value
        switch outcome {
        case .failure(let error): phase = .failed(error)
        case .success(let (history, matches)):
            self.history = history
            rows = matches.map { name, match in
                switch match {
                case .certain(let id): NameRow(name: name, isCertain: true, choice: .choice(for: id))
                case .likely(let id): NameRow(name: name, isCertain: false, choice: .choice(for: id))
                case .none(let muscle): NameRow(name: name, isCertain: false, choice: muscle.map { .own(muscle: $0) })
                }
            }
            // Halving a weight is nothing to do unseen.
            // The app's own export already counts the way the app does.
            for index in rows.indices {
                if history.source == .atrox { rows[index].isBothSides = false } else if countsOneSide(rows[index]) { rows[index].isCertain = false }
            }
            known = (try? await importer.alreadyHere(history, userId: userId)) ?? []
            phase = .review
        }
    }

    func startOver() {
        history = nil
        rows = []
        phase = .pick
    }

    // MARK: Review

    var toCheck: [NameRow] { rows.filter { !$0.isCertain } }
    var matched: [NameRow] { rows.filter(\.isCertain) }
    var unsettled: Int { rows.count { $0.choice == nil } }
    /// Workouts that would be added: not here yet, and with at least one exercise that is not left out.
    var newWorkouts: Int {
        guard let history else { return 0 }
        let left = Set(rows.filter { $0.choice == .leaveOut }.map(\.name))
        return history.workouts.enumerated().count { index, workout in
            !known.contains(index) && workout.exercises.contains { !left.contains($0.name) }
        }
    }
    var needsUnit: Bool { history?.needsUnit == true }
    var canAdd: Bool { phase == .review && unsettled == 0 && newWorkouts > 0 }

    func choose(_ choice: ImportChoice, for name: String) {
        guard let index = rows.firstIndex(where: { $0.name == name }) else { return }
        rows[index].choice = choice
    }

    /// Whether the exercise this becomes counts the weight of one side (plate-loaded leg press, hack squat).
    func countsOneSide(_ row: NameRow) -> Bool {
        guard case .catalog(let id) = row.choice else { return false }
        return items.first { $0.id == id }?.loadConvention == "per_side"
    }

    func setBothSides(_ isBoth: Bool, for name: String) {
        guard let index = rows.firstIndex(where: { $0.name == name }) else { return }
        rows[index].isBothSides = isBoth
    }

    /// An exercise picked in the library: one of the catalogue, or an own one, which is then used by its name.
    func pick(_ id: String, for name: String) { choose(.choice(for: id), for: name) }

    func exerciseName(_ id: String) -> String { items.first { $0.id == id }?.name(languageCode: languageCode) ?? id }

    // MARK: Adding

    func add() async {
        guard canAdd, let history else { return }
        phase = .adding
        let ready = history.withWeights(in: unit == .pounds ? .pounds : .kilograms)
        let choices = Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.choice.map { (row.name, $0) } })
        let halved = Set(rows.filter { countsOneSide($0) && $0.isBothSides }.map(\.name))
        do {
            let receipt = try await importer.run(ready, choices: choices, halved: halved, userId: userId)
            // An import that added nothing must not take the place of the one that can still be taken back.
            if !receipt.workoutIds.isEmpty { remember(receipt) }
            await onChanged()
            Haptics.play(.success)
            phase = .done(receipt)
        } catch {
            Log.app.error("Import failed: \(error)")
            phase = .failed(.unknownFormat)
        }
    }

    func undoLast() async {
        guard let receipt = lastReceipt else { return }
        let before = phase
        phase = .adding
        do {
            try await importer.undo(receipt, userId: userId)
            remember(nil)
            await onChanged()
            startOver()
        } catch {
            Log.app.error("Import could not be taken back: \(error)")
            phase = before
        }
    }

    private func remember(_ receipt: ImportReceipt?) {
        lastReceipt = receipt?.workoutIds.isEmpty == false ? receipt : nil
        defaults.set(lastReceipt.flatMap { try? JSONEncoder().encode($0) }, forKey: receiptKey)
    }
}

private extension ImportChoice {
    /// Library ids of own exercises are UUIDs.
    static func choice(for id: String) -> ImportChoice { UUID(uuidString: id).map(ImportChoice.existing) ?? .catalog(id) }
}

extension AppContainer {
    func makeImportModel() async -> ImportModel? {
        guard let modelContainer, let user = await currentUser(), let context = await makeHistoryContext() else { return nil }
        let items = (try? LibraryModel.fetchItems(container: modelContainer, userId: user.id, catalogOnly: false)) ?? []
        return ImportModel(
            userId: user.id,
            importer: WorkoutImporter(modelContainer: modelContainer, records: SwiftDataPersonalRecordService(modelContainer: modelContainer)),
            items: items, unit: context.unit, languageCode: context.languageCode
        ) { [weak self] in
            guard let self else { return }
            await scoreService?.rebuildHistory(userId: user.id)
            await refreshScores()
            historyEvents.changed()
        }
    }

    /// Every finished workout as a CSV file in the temporary folder; nil when there is nothing to export or no room for it.
    func makeWorkoutFile() async -> URL? {
        guard let context = await makeHistoryContext(),
              let workouts = try? await context.workouts.finishedWorkouts(userId: context.userId, before: nil, limit: .max), !workouts.isEmpty
        else { return nil }
        let byId = await context.loadNames()
        let refs = Set(workouts.flatMap(\.exercises).map(\.ref))
        let names = Dictionary(uniqueKeysWithValues: refs.map { ($0, byId[ActiveWorkoutModel.id(of: $0)] ?? ActiveWorkoutModel.id(of: $0)) })
        let day = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ATROX-workouts-\(day).csv")
        do {
            try await Task.detached(priority: .userInitiated) {
                try WorkoutCSV.text(workouts, names: names).write(to: url, atomically: true, encoding: .utf8)
            }.value
            return url
        } catch {
            Log.app.error("The workout file could not be written: \(error)")
            return nil
        }
    }
}

/// An import the shell should open, with the file when one was shared to the app.
struct ImportRequest: Identifiable, Equatable {
    let id = UUID()
    var file: URL?
}

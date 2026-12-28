import DataKit
import DesignSystem
import Foundation
import Observation
import UIKit

/// State behind the Profile tab: profile, weight history, settings and the consent choice that settings shows.
@MainActor
@Observable
final class ProfileModel {
    enum LoadState: Equatable { case loading, loaded, failed }

    private(set) var loadState: LoadState = .loading
    private(set) var profile: ProfileSnapshot?
    /// Newest day first.
    private(set) var measurements: [MeasurementSnapshot] = []
    private(set) var settings = SettingsInput()
    private(set) var contribution: ConsentStatus = .notAsked
    /// Newest first.
    private(set) var consentHistory: [ConsentSnapshot] = []
    /// A save or delete went wrong; the screen that triggered it shows a message.
    private(set) var actionFailed = false
    /// The user connected Apple Health; new weigh-ins there are then imported by themselves (`HealthAutoImporter`).
    private(set) var isHealthConnected = false
    private(set) var isConnectingHealth = false
    /// What the anonymous contribution sent (or would send) for last month; nil while loading or when there is nothing.
    private(set) var contributionPreview: (payload: ContributionPayload, wasSent: Bool)?
    private(set) var contributionPreviewLoaded = false
    /// Which poses each weigh-in has a progress photo for (on-device only).
    private(set) var photoIndex: [UUID: Set<ProgressPose>] = [:]

    let userId: UUID
    let email: String?
    /// Whose settings the phone wears: a guest's stay theirs until an account takes them over.
    private let isGuest: Bool
    /// False until the account's own rows have arrived: a settings row written before that would stand in their way.
    private let isRestored: @MainActor () async -> Bool
    private let profiles: any ProfileRepository
    private let measurementRepository: any MeasurementRepository
    private let settingsRepository: any SettingsRepository
    private let consents: ConsentService
    private let appearance: AppearanceSettings
    private let health: any HealthService
    private let healthConnection: HealthConnection
    private let contributionService: ContributionService?
    private let workouts: (any WorkoutRepository)?
    let photos: ProgressPhotoStore
    /// Called after the user added a weigh-in, so the rewards can count it.
    @ObservationIgnored var onLogged: (@MainActor () -> Void)?
    /// Called after the profile or a weigh-in changed: calorie target and score are worked out from them.
    @ObservationIgnored var onBodyChanged: (@MainActor () -> Void)?
    /// Called once the user connected Health, so the first import runs at once.
    @ObservationIgnored var onHealthConnected: (@MainActor () async -> Void)?
    private let deviceDefaults: UserDefaults
    private let now: () -> Date
    private let calendar: Calendar

    init(
        userId: UUID, email: String?, isGuest: Bool = false, isRestored: @escaping @MainActor () async -> Bool = { true },
        profiles: any ProfileRepository, measurements: any MeasurementRepository,
        settings: any SettingsRepository, consents: ConsentService, appearance: AppearanceSettings,
        health: any HealthService = UnavailableHealthService(), healthConnection: HealthConnection = HealthConnection(),
        contribution: ContributionService? = nil,
        workouts: (any WorkoutRepository)? = nil, photos: ProgressPhotoStore = .shared, deviceDefaults: UserDefaults = .standard,
        now: @escaping () -> Date = { Date() }, calendar: Calendar = .current
    ) {
        self.userId = userId
        self.email = email
        self.isGuest = isGuest
        self.isRestored = isRestored
        self.profiles = profiles
        self.measurementRepository = measurements
        self.settingsRepository = settings
        self.consents = consents
        self.appearance = appearance
        self.health = health
        self.healthConnection = healthConnection
        self.contributionService = contribution
        self.workouts = workouts
        self.photos = photos
        self.deviceDefaults = deviceDefaults
        self.now = now
        self.calendar = calendar
    }

    // MARK: Loading

    func load() async {
        do {
            profile = try await profiles.profile(userId: userId)
            measurements = try await measurementRepository.all(userId: userId)
            photoIndex = photos.index(userId: userId)
            isHealthConnected = healthConnection.isConnected(userId: userId)
            if await isRestored() {
                settings = try await DeviceSettingsSync(repository: settingsRepository, appearance: appearance, defaults: deviceDefaults)
                    .run(userId: userId, isGuest: isGuest)
            } else {
                settings = DeviceSettings(defaults: deviceDefaults, theme: appearance.theme).applied(to: SettingsInput())
            }
            try await refreshConsent()
            loadState = .loaded
        } catch {
            Log.app.error("Profile load failed: \(error)")
            loadState = .failed
        }
    }

    private func refreshConsent() async throws {
        contribution = try await consents.status(of: .mlContribution, userId: userId)
        consentHistory = try await consents.history(userId: userId)
    }

    // MARK: Derived values

    var unitSystem: UnitSystem { profile?.input.unitSystem ?? .metric }
    var weightUnit: WeightUnit { unitSystem == .imperial ? .pounds : .kilograms }
    var lengthUnit: LengthUnit { unitSystem == .imperial ? .feetInches : .centimeters }

    var displayName: String? {
        let parts = [profile?.input.firstName, profile?.input.lastName].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    var age: Int? {
        profile.map { OnboardingRules.age(birthDate: $0.input.birthDate, now: now(), calendar: calendar) }
    }

    var latestWeightKg: Double? { measurements.first?.input.weightKg }
    var trendPoints: [WeightPoint] { MeasurementTrend.points(from: measurements) }
    var weightChangeKg: Double? { MeasurementTrend.change(of: trendPoints) }
    var isHealthAvailable: Bool { health.isAvailable }
    var isContributing: Bool { contribution.isGranted }

    // MARK: Profile

    @discardableResult
    func saveProfile(_ input: ProfileInput) async -> Bool {
        let didSave = await perform { [self] in profile = try await profiles.upsert(input, userId: userId) }
        if didSave { onBodyChanged?() }
        return didSave
    }

    /// One switch for everything: profile unit system plus the weight and length units in settings.
    func setUnitSystem(_ system: UnitSystem) async {
        guard var input = profile?.input, input.unitSystem != system else { return }
        input.unitSystem = system
        let didSave = await perform { [self] in profile = try await profiles.upsert(input, userId: userId) }
        guard didSave else { return }
        await updateSettings { settings in
            settings.weightUnit = system == .imperial ? .lb : .kg
            settings.lengthUnit = system == .imperial ? .inch : .cm
        }
    }

    // MARK: Measurements

    @discardableResult
    func addMeasurement(
        weightKg: Double, date: Date, bodyFatPct: Double? = nil,
        circumferences: BodyCircumferences = BodyCircumferences(), photos images: [ProgressPose: UIImage] = [:]
    ) async -> Bool {
        guard OnboardingRules.isValidWeight(kg: weightKg) else { return false }
        // One entry per day, as the Calories weigh-in keeps it: a second save that day updates the first, keeping
        // what the form left empty (body fat, tape sites, photo poses).
        let sameDay = measurements.first { calendar.isDate($0.input.date, inSameDayAs: date) }
        var tape = sameDay?.input.circumferences ?? BodyCircumferences()
        for site in BodyCircumferences.Site.allCases where circumferences[site] != nil { tape[site] = circumferences[site] }
        let input = MeasurementInput(
            date: sameDay?.input.date ?? date, weightKg: weightKg, bodyFatPct: bodyFatPct ?? sameDay?.input.bodyFatPct,
            circumferences: tape
        )
        let didSave = await perform { [self] in
            let saved = if let sameDay {
                try await measurementRepository.update(id: sameDay.id, with: input)
            } else {
                try await measurementRepository.add(input, userId: userId)
            }
            for (pose, image) in images {
                try photos.save(image, userId: userId, measurementId: saved.id, pose: pose)
            }
            photoIndex = photos.index(userId: userId)
            measurements = try await measurementRepository.all(userId: userId)
        }
        // Mirror into Health when the user allowed it; a failure there never blocks the local save.
        if didSave, await health.canWriteWeight() { await health.saveWeight(kilograms: weightKg, date: date) }
        if didSave {
            onLogged?()
            onBodyChanged?()
        }
        return didSave
    }

    /// "Connect Apple Health": shows the permission sheet, then imports what Health has. After this, new readings arrive
    /// without a press. Denied or unavailable Health simply imports nothing.
    func connectHealth() async {
        guard health.isAvailable, !isConnectingHealth else { return }
        isConnectingHealth = true
        defer { isConnectingHealth = false }
        _ = await health.requestAuthorization()
        healthConnection.markConnected(userId: userId)
        isHealthConnected = true
        await onHealthConnected?()
        await reloadMeasurements()
    }

    /// Health brought new weigh-ins in while the screen was open (Health may have been connected from another screen).
    func reloadMeasurements() async {
        isHealthConnected = healthConnection.isConnected(userId: userId)
        guard let fresh = try? await measurementRepository.all(userId: userId) else { return }
        measurements = fresh
        // Photos taken on the other tab's form belong to these weigh-ins too.
        photoIndex = photos.index(userId: userId)
    }

    func deleteMeasurement(id: UUID) async {
        let didDelete = await perform { [self] in
            try await measurementRepository.delete(id: id)
            photos.delete(userId: userId, measurementId: id)
            photoIndex = photos.index(userId: userId)
            measurements = try await measurementRepository.all(userId: userId)
        }
        guard didDelete else { return }
        Haptics.play(HapticMoment.removed)
        onBodyChanged?()
    }

    // MARK: Settings

    func setTheme(_ theme: ThemePreference) async {
        appearance.theme = theme  // Apply at once; the repository write follows.
        await updateSettings { $0.theme = theme }
    }

    private func updateSettings(_ change: (inout SettingsInput) -> Void) async {
        // The row, not the copy read when the page opened: rest and plates may have been written since.
        var updated = (try? await settingsRepository.settings(userId: userId).input) ?? settings
        change(&updated)
        let input = updated
        await perform { [self] in settings = try await settingsRepository.update(input, userId: userId).input }
    }

    // MARK: Privacy

    /// The privacy switch. Turning it on is an explicit opt-in; turning it off appends a withdrawal row.
    func setContribution(_ granted: Bool) async {
        await perform { [self] in
            if granted {
                try await consents.setContribution(true, userId: userId)
            } else {
                try await consents.withdrawContribution(userId: userId)
                // Delete what the server holds under the device key and forget the key. A failed request is retried at
                // the next launch (`ContributionService.sendIfDue`), so it does not undo the withdrawal.
                try? await contributionService?.withdraw(userId: userId)
                contributionPreview = nil
            }
            try await refreshConsent()
        }
    }

    func loadContributionPreview() async {
        contributionPreview = await contributionService?.lastMonthPreview(userId: userId)
        contributionPreviewLoaded = true
    }

    @discardableResult
    private func perform(_ work: () async throws -> Void) async -> Bool {
        actionFailed = false
        do {
            try await work()
            return true
        } catch {
            Log.app.error("Profile action failed: \(error)")
            actionFailed = true
            return false
        }
    }
}

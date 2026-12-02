import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// Units, language, theme, privacy and the account actions.
struct SettingsView: View {
    let model: ProfileModel
    let account: AccountModel
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var workoutPresenter
    @Environment(\.locale) private var locale
    @State private var confirmsSignOut = false
    /// Rows that have not reached the server; signing out deletes the device's copy (P045).
    @State private var unsyncedCount = 0
    @AppStorage(WorkoutPreferences.showRirKey) private var showsRir = true
    @AppStorage(WorkoutPreferences.keepAwakeKey) private var keepAwake = true
    @AppStorage(WorkoutPreferences.restAutoStartKey) private var restAutoStart = true
    @AppStorage(WorkoutPreferences.liveActivityKey) private var liveActivity = true
    @AppStorage(AnalyticsService.enabledKey) private var analyticsEnabled = true

    var body: some View {
        @Bindable var language = container.language
        Form {
            Section("settings.section.profile") {
                if container.social != nil {
                    NavigationLink(value: ProfileRoute.sharing) { Label("social.sharing.title", systemImage: "person.2") }
                        .accessibilityIdentifier("settings-sharing")
                }
                NavigationLink(value: ProfileRoute.editProfile) { Label("profile.row.edit", systemImage: "person.text.rectangle") }
                    .accessibilityIdentifier("profile-edit")
                NavigationLink(value: ProfileRoute.measurements) { Label("profile.row.measurements", systemImage: "scalemass") }
                    .accessibilityIdentifier("profile-measurements")
                NavigationLink(value: ProfileRoute.about) { Label("profile.row.about", systemImage: "info.circle") }
                    .accessibilityIdentifier("profile-about")
            }
            Section("settings.section.preferences") {
                Picker("settings.units", selection: Binding(
                    get: { model.unitSystem }, set: { value in
                        Task {
                            await model.setUnitSystem(value)
                            container.unitRevision += 1
                            await workoutPresenter.rebuild(container: container)
                        }
                    }
                )) {
                    Text("onboarding.units.metric").tag(UnitSystem.metric)
                    Text("onboarding.units.imperial").tag(UnitSystem.imperial)
                }
                .accessibilityIdentifier("settings-units")
                Picker("settings.language.title", selection: $language.language) {
                    ForEach(AppLanguage.allCases) { option in
                        if let name = option.nativeName { Text(verbatim: name).tag(option) } else {
                            Text("settings.language.system").tag(option)
                        }
                    }
                }
                .accessibilityIdentifier("settings-language")
                Picker("settings.theme", selection: Binding(
                    get: { container.appearance.theme }, set: { value in Task { await model.setTheme(value) } }
                )) {
                    Text("settings.theme.system").tag(ThemePreference.system)
                    Text("settings.theme.dark").tag(ThemePreference.dark)
                    Text("settings.theme.light").tag(ThemePreference.light)
                }
                .accessibilityIdentifier("settings-theme")
            }
            Section("settings.section.workout") {
                Toggle("settings.workout.rir", isOn: $showsRir).accessibilityIdentifier("settings-workout-rir")
                Toggle("settings.workout.keepAwake", isOn: $keepAwake).accessibilityIdentifier("settings-workout-awake")
                Toggle("settings.workout.restAuto", isOn: $restAutoStart).accessibilityIdentifier("settings-workout-rest")
                Toggle("settings.workout.liveActivity", isOn: $liveActivity)
                    .accessibilityIdentifier("settings-workout-live-activity")
                    .onChange(of: liveActivity) { Task { await container.liveActivity?.preferenceChanged() } }
            }
            WeeklySummarySettingsSection()
            PlateSettingsSection(unit: model.unitSystem == .imperial ? .pounds : .kilograms)
            CoachSettingsSection()
            privacy
            accountSection
        }
        .scrollContentBackground(.hidden)
        .background(DSColor.background)
        .navigationTitle("settings.title")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("settings-screen")
    }

    private var privacy: some View {
        Section {
            Toggle("settings.contribution", isOn: Binding(
                get: { model.isContributing }, set: { value in Task { await model.setContribution(value) } }
            ))
            .accessibilityIdentifier("settings-contribution")
            if model.isContributing {
                NavigationLink(value: ProfileRoute.contributionPreview) { Text("settings.contribution.preview") }
                    .accessibilityIdentifier("settings-contribution-preview")
            }
            Toggle("settings.analytics", isOn: $analyticsEnabled)
                .accessibilityIdentifier("settings-analytics")
            NavigationLink(value: ProfileRoute.consentHistory) { Text("settings.consentHistory") }
                .accessibilityIdentifier("settings-consent-history")
        } header: {
            SettingsInfoHeader("settings.section.privacy") {
                Text("settings.contribution.footer")
                Text("settings.analytics.footer")
            }
        }
    }

    private var accountSection: some View {
        Section("settings.section.account") {
            if let email = model.email { LabeledContent("settings.account.email") { Text(verbatim: email) } }
            syncRow
            Button("account.signOut", role: .destructive) {
                Task {
                    unsyncedCount = await container.sync?.unsyncedCount() ?? 0
                    confirmsSignOut = true
                }
            }
            .confirmationDialog("account.signOut.confirm", isPresented: $confirmsSignOut, titleVisibility: .visible) {
                Button("account.signOut", role: .destructive) { Task { await container.signOut() } }
            } message: {
                if workoutPresenter.hasActiveWorkout {
                    Text("account.signOut.activeWorkout")
                } else if unsyncedCount > 0 {
                    Text("account.signOut.unsynced \(unsyncedCount)")
                } else {
                    Text("account.signOut.localData")
                }
            }
                .accessibilityIdentifier("settings-sign-out")
            exportRow
            NavigationLink(value: ProfileRoute.deleteAccount) {
                Text("account.delete").foregroundStyle(DSColor.error)
            }
            .accessibilityIdentifier("settings-delete-account")
        }
    }

    /// Manual sync; the Profile card only appears when sync needs attention.
    @ViewBuilder private var syncRow: some View {
        if let sync = container.sync, sync.isAvailable {
            Button { sync.request(.manual) } label: {
                LabeledContent("sync.action.now") {
                    if !SyncStatusPresenter.canSyncNow(phase: sync.phase) {
                        ProgressView()
                    } else if let date = sync.lastSyncedAt {
                        Text("sync.status.lastSynced \(date.formatted(.relative(presentation: .named).locale(locale)))")
                    } else {
                        Text("sync.status.never")
                    }
                }
            }
            .disabled(!SyncStatusPresenter.canSyncNow(phase: sync.phase))
            .accessibilityIdentifier("settings-sync-now")
        }
    }

    @ViewBuilder private var exportRow: some View {
        if account.isExporting {
            HStack { Text("account.export.working"); Spacer(); ProgressView() }
        } else if let url = account.exportURL {
            ShareLink(item: url) { Label("account.export.share", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("settings-export-share")
        } else {
            Button("account.export") { Task { await account.export() } }
                .accessibilityIdentifier("settings-export")
            if account.exportFailed {
                Text("account.export.failed").font(DSFont.footnote).foregroundStyle(DSColor.error)
            }
        }
    }
}

/// Every consent decision on record, newest first.
struct ConsentHistoryView: View {
    let model: ProfileModel

    var body: some View {
        List {
            if model.consentHistory.isEmpty {
                Text("consent.history.empty").foregroundStyle(DSColor.textSecondary)
            }
            ForEach(model.consentHistory) { entry in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    HStack {
                        Self.title(for: entry.kind)
                        Spacer()
                        Text(entry.granted ? "consent.history.granted" : "consent.history.declined")
                            .foregroundStyle(entry.granted ? DSColor.success : DSColor.textSecondary)
                    }
                    HStack(spacing: Spacing.sm) {
                        Text(entry.createdAt, format: .dateTime.day().month().year().hour().minute())
                        Text("consent.history.version \(entry.version)")
                    }
                    .font(DSFont.footnote)
                    .foregroundStyle(DSColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            .listRowBackground(DSColor.surface)
        }
        .scrollContentBackground(.hidden)
        .background(DSColor.background)
        .navigationTitle("settings.consentHistory")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("consent-history")
    }

    private static func title(for kind: ConsentKind) -> Text {
        switch kind {
        case .terms: Text("consent.kind.terms")
        case .privacy: Text("consent.kind.privacy")
        case .aiSharing: Text("consent.kind.aiSharing")
        case .mlContribution: Text("consent.kind.mlContribution")
        case .foodAISharing: Text("consent.kind.foodAISharing")
        }
    }
}

/// Default bar and the plates the user owns (used by the plate calculator and warm-up sets).
struct PlateSettingsSection: View {
    let unit: PlateUnit
    @AppStorage(PlatePreferences.barTypeKey) private var barTypeRaw = BarType.olympic20.rawValue
    @AppStorage(PlatePreferences.customBarKgKey) private var customBarKg = 20.0
    @AppStorage(PlatePreferences.ownedKey(.kilograms))
    private var ownedKg = PlatePreferences.encode(PlateDefaults.denominations(for: .kilograms))
    @AppStorage(PlatePreferences.ownedKey(.pounds))
    private var ownedLb = PlatePreferences.encode(PlateDefaults.denominations(for: .pounds))

    private var symbol: String { unit == .kilograms ? "kg" : "lb" }
    private var owned: Binding<String> { unit == .kilograms ? $ownedKg : $ownedLb }

    var body: some View {
        Section {
            Picker("settings.workout.bar", selection: $barTypeRaw) {
                ForEach(BarType.allCases, id: \.rawValue) { type in
                    Text(verbatim: Self.name(type, unit: unit)).tag(type.rawValue)
                }
            }
            .accessibilityIdentifier("settings-bar")
            if barTypeRaw == BarType.custom.rawValue {
                Stepper(value: $customBarKg, in: 0...50, step: 0.5) {
                    Text(verbatim: "\(PlateCalculatorView.format(unit == .kilograms ? customBarKg : customBarKg * 2.2046226218)) \(symbol)")
                }
            }
            ForEach(PlateDefaults.denominations(for: unit), id: \.self) { plate in
                Toggle(isOn: Binding(
                    get: { PlatePreferences.decode(owned.wrappedValue).contains(plate) },
                    set: { isOn in
                        var plates = Set(PlatePreferences.decode(owned.wrappedValue))
                        if isOn { plates.insert(plate) } else { plates.remove(plate) }
                        owned.wrappedValue = PlatePreferences.encode(plates.sorted(by: >))
                    }
                )) {
                    Text(verbatim: "\(PlateCalculatorView.format(plate)) \(symbol)")
                }
            }
        } header: {
            SettingsInfoHeader("settings.section.plates") {
                Text("settings.plates.footer")
            }
        }
    }

    private static func name(_ type: BarType, unit: PlateUnit) -> String {
        let name = switch type {
        case .olympic20: String(localized: "plates.bar.olympic20")
        case .olympic15: String(localized: "plates.bar.olympic15")
        case .ez: String(localized: "plates.bar.ez")
        case .custom: String(localized: "plates.bar.custom")
        }
        guard let weight = type.weight(in: unit) else { return name }
        return "\(name) · \(PlateCalculatorView.format(weight)) \(unit == .kilograms ? "kg" : "lb")"
    }
}

/// Weekly summary notification: on/off and the time of day (Sundays).
struct WeeklySummarySettingsSection: View {
    @Environment(AppContainer.self) private var container
    @AppStorage(WeeklySummarySettings.enabledKey) private var enabled = true
    @AppStorage(WeeklySummarySettings.hourKey) private var hour = WeeklySchedule.defaultHour
    @AppStorage(WeeklySummarySettings.minuteKey) private var minute = 0

    var body: some View {
        Section {
            Toggle("settings.weekly.enabled", isOn: $enabled).accessibilityIdentifier("settings-weekly-enabled")
            if enabled {
                DatePicker("settings.weekly.time", selection: time, displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier("settings-weekly-time")
            }
        } header: {
            SettingsInfoHeader("settings.weekly.section") {
                Text("settings.weekly.footer")
            }
        }
        .onChange(of: enabled) { _, isOn in
            Task {
                if isOn { _ = await UserNotificationService().requestAuthorization() }
                await container.rescheduleWeeklySummary()
            }
        }
        .onChange(of: hour) { Task { await container.rescheduleWeeklySummary() } }
        .onChange(of: minute) { Task { await container.rescheduleWeeklySummary() } }
    }

    private var time: Binding<Date> {
        Binding(
            get: { Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now },
            set: { value in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                hour = parts.hour ?? WeeklySchedule.defaultHour
                minute = parts.minute ?? 0
            }
        )
    }
}

/// Section header with a small info button; the explanation opens in a popover instead of a long footer.
struct SettingsInfoHeader<Info: View>: View {
    private let title: LocalizedStringKey
    private let info: Info
    @State private var isShown = false

    init(_ title: LocalizedStringKey, @ViewBuilder info: () -> Info) {
        self.title = title
        self.info = info()
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Button {
                isShown = true
            } label: {
                Image(systemName: "info.circle")
                    .imageScale(.small)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("settings.info.label")
            .popover(isPresented: $isShown) {
                VStack(alignment: .leading, spacing: 8) { info }
                    .font(.subheadline)
                    .textCase(nil)
                    .padding()
                    .frame(idealWidth: 280)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}

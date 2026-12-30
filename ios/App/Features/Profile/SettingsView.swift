import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// Settings hub: who I am (account and sync), how the app looks, and the doors to the longer pages (workout, coach,
/// privacy, about). Short on purpose: every list of switches lives one level down.
struct SettingsView: View {
    let model: ProfileModel
    let account: AccountModel
    @Environment(AppContainer.self) private var container
    @Environment(ActiveWorkoutPresenter.self) private var workoutPresenter
    @Environment(\.locale) private var locale
    @AppStorage(Haptics.enabledKey) private var haptics = true
    @State private var confirmsSignOut = false
    @State private var showsAccountSheet = false
    @State private var workoutFile: WorkoutFile?
    @State private var makesFile = false
    @State private var confirmsErase = false
    /// Rows that have not reached the server; signing out deletes the device's copy (P045).
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var unsyncedCount = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                accountCard
                section("settings.section.profile") {
                    ProfileNavRow("profile.row.edit", systemImage: "person.text.rectangle", route: .editProfile, identifier: "profile-edit")
                    ProfileDivider()
                    ProfileNavRow(
                        "profile.row.measurements", systemImage: "scalemass", route: .measurements, identifier: "profile-measurements"
                    )
                    if container.social != nil {
                        ProfileDivider()
                        ProfileNavRow("social.sharing.title", systemImage: "person.2", route: .sharing, identifier: "settings-sharing")
                    }
                }
                section("settings.section.preferences") { preferences }
                section("settings.section.app") {
                    ProfileNavRow(
                        "settings.section.workout", systemImage: "dumbbell", route: .workoutSettings,
                        identifier: "settings-workout"
                    )
                    if container.coach != nil, !container.isGuest {
                        ProfileDivider()
                        ProfileNavRow(
                            "settings.coach.section", systemImage: AppTab.coach.systemImage, route: .coachSettings, identifier: "settings-coach"
                        )
                    }
                    ProfileDivider()
                    ProfileNavRow(
                        "settings.row.data", systemImage: "hand.raised", route: .privacySettings,
                        identifier: "settings-privacy"
                    )
                    ProfileDivider()
                    ProfileNavRow(
                        "profile.row.about", systemImage: "info.circle", route: .about, tint: DSColor.textSecondary,
                        identifier: "profile-about"
                    )
                }
                section("settings.section.account") { accountActions }
                #if DEBUG
                if container.debugProSwitch != nil {
                    section("settings.section.developer") { debugProRow }
                }
                #endif
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .profileColumn()
        }
        .scrollIndicators(.hidden)
        .workoutScreen()
        .navigationTitle("settings.title")
        .navigationBarTitleDisplayMode(.inline)
        .screenIdentifier("settings-screen")
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                .padding(.leading, Spacing.xs)
                .accessibilityAddTraits(.isHeader)
            ProfileGroup(content: content)
        }
    }

    // MARK: Account

    /// The signed-in address and, when sync runs, when it last reached the server, with "Sync now".
    private var accountCard: some View {
        ProfileGroup {
            HStack(spacing: Spacing.md) {
                ProfileIcon(systemImage: "person.crop.circle.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(container.isGuest ? "settings.section.account" : "settings.account.email").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    if container.isGuest {
                        Text("guest.settings.none").font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                    } else if let email = model.email {
                        Text(verbatim: email).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                    } else {
                        Text(verbatim: "—").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
            .frame(minHeight: HitTarget.button)
            .accessibilityElement(children: .combine)
            if !container.isGuest, let sync = container.sync, sync.isAvailable {
                ProfileDivider()
                syncRow(sync)
            }
        }
    }

    private func syncRow(_ sync: SyncCoordinator) -> some View {
        let canSync = SyncStatusPresenter.canSyncNow(phase: sync.phase)
        return Button { sync.request(.manual) } label: {
            ProfileRowLabel("sync.action.now", systemImage: "arrow.triangle.2.circlepath", subtitle: lastSynced(sync), showsChevron: false) {
                if !canSync { ProgressView() }
            }
        }
        .buttonStyle(RowPressStyle())
        .disabled(!canSync)
        .accessibilityIdentifier("settings-sync-now")
    }

    private func lastSynced(_ sync: SyncCoordinator) -> Text {
        if let date = sync.lastSyncedAt {
            Text("sync.status.lastSynced \(date.formatted(.relative(presentation: .named).locale(locale)))")
        } else {
            Text("sync.status.never")
        }
    }

    // MARK: Preferences

    @ViewBuilder private var preferences: some View {
        @Bindable var language = container.language
        menuRow("settings.units", systemImage: "ruler", value: model.unitSystem == .imperial
            ? Text("onboarding.units.imperial") : Text("onboarding.units.metric"), identifier: "settings-units") {
            Picker("settings.units", selection: Binding(
                get: { model.unitSystem }, set: { value in
                    Task {
                        await model.setUnitSystem(value)
                        container.unitRevision += 1
                        await workoutPresenter.displayChanged(container: container)
                    }
                }
            )) {
                Text("onboarding.units.metric").tag(UnitSystem.metric)
                Text("onboarding.units.imperial").tag(UnitSystem.imperial)
            }
        }
        ProfileDivider()
        menuRow("settings.language.title", systemImage: "globe", value: languageName(language.language), identifier: "settings-language") {
            Picker("settings.language.title", selection: $language.language) {
                ForEach(AppLanguage.allCases) { option in
                    if let name = option.nativeName { Text(verbatim: name).tag(option) } else {
                        Text("settings.language.system").tag(option)
                    }
                }
            }
        }
        ProfileDivider()
        menuRow("settings.theme", systemImage: "circle.lefthalf.filled", value: themeName(container.appearance.theme),
                identifier: "settings-theme") {
            Picker("settings.theme", selection: Binding(
                get: { container.appearance.theme }, set: { value in Task { await model.setTheme(value) } }
            )) {
                Text("settings.theme.system").tag(ThemePreference.system)
                Text("settings.theme.dark").tag(ThemePreference.dark)
                Text("settings.theme.light").tag(ThemePreference.light)
            }
        }
        ProfileDivider()
        ProfileRowLabel("settings.haptics", systemImage: "iphone.radiowaves.left.and.right", showsChevron: false) {
            Toggle("settings.haptics", isOn: $haptics).labelsHidden()
                .accessibilityIdentifier("settings-haptics")
                // Switched on, it answers with what it does.
                .onChange(of: haptics) { if haptics { Haptics.play(HapticMoment.goal) } }
        }
    }

    /// A row that opens a menu of choices; the current one shows on the right.
    private func menuRow<Choices: View>(
        _ title: LocalizedStringKey, systemImage: String, value: Text, identifier: String, @ViewBuilder choices: () -> Choices
    ) -> some View {
        Menu { choices() } label: {
            ProfileRowLabel(title, systemImage: systemImage, showsChevron: false) {
                HStack(spacing: Spacing.xxs) {
                    value
                    Image(systemName: "chevron.up.chevron.down").font(DSFont.icon(.tiny)).accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .menuOrder(.fixed)
        .accessibilityIdentifier(identifier)
    }

    private func languageName(_ language: AppLanguage) -> Text {
        language.nativeName.map { Text(verbatim: $0) } ?? Text("settings.language.system")
    }

    private func themeName(_ theme: ThemePreference) -> Text {
        switch theme {
        case .system: Text("settings.theme.system")
        case .dark: Text("settings.theme.dark")
        case .light: Text("settings.theme.light")
        }
    }

    #if DEBUG
    /// Debug builds only: every Pro gate opens without a purchase, and closes again when switched off.
    private var debugProRow: some View {
        ProfileRowLabel(
            "settings.debug.pro", systemImage: "crown", tint: DSColor.highlight, subtitle: Text("settings.debug.pro.footer"),
            showsChevron: false
        ) {
            Toggle("settings.debug.pro", isOn: Binding(
                get: { container.purchases.entitlements.debugForcesPro }, set: { container.setDebugPro($0) }
            ))
            .labelsHidden()
            .accessibilityIdentifier("settings-debug-pro")
        }
    }
    #endif

    // MARK: Account actions

    @ViewBuilder private var accountActions: some View {
        if container.isGuest { guestActions } else { memberActions }
    }

    private var importRow: some View {
        Button { container.importRequest = ImportRequest() } label: {
            ProfileRowLabel("import.row", systemImage: "square.and.arrow.down.on.square", subtitle: Text(verbatim: "Strong, Hevy"), showsChevron: false)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("settings-import")
    }

    /// The whole training log as a CSV file, made on the device.
    private var workoutExportRow: some View {
        Button {
            Task {
                makesFile = true
                // Made anew each time: a file from before the last workout would be missing it.
                workoutFile = await container.makeWorkoutFile().map(WorkoutFile.init)
                makesFile = false
            }
        } label: {
            ProfileRowLabel("export.workouts", systemImage: "tablecells", subtitle: Text(verbatim: "CSV"), showsChevron: false) {
                if makesFile { ProgressView() }
            }
        }
        .buttonStyle(RowPressStyle())
        .disabled(makesFile)
        .accessibilityIdentifier("settings-export-workouts")
        .sheet(item: $workoutFile) { file in
            ActivitySheet(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private var guestActions: some View {
        importRow
        ProfileDivider()
        workoutExportRow
        ProfileDivider()
        Button { showsAccountSheet = true } label: {
            ProfileRowLabel("guest.create", systemImage: "person.badge.plus", showsChevron: false)
        }
        .buttonStyle(RowPressStyle())
        .sheet(isPresented: $showsAccountSheet) { AccountSheet() }
        .accessibilityIdentifier("settings-create-account")
        ProfileDivider()
        Button { confirmsErase = true } label: {
            ProfileRowLabel("guest.erase", systemImage: "trash", tint: DSColor.error, showsChevron: false)
        }
        .buttonStyle(RowPressStyle())
        .confirmationDialog("guest.erase.confirm", isPresented: $confirmsErase, titleVisibility: .visible) {
            Button("guest.erase", role: .destructive) { Task { await container.eraseGuest() } }
        } message: {
            Text("guest.erase.message")
        }
        .accessibilityIdentifier("settings-erase-guest")
    }

    @ViewBuilder private var memberActions: some View {
        NavigationLink(value: ProfileRoute.paywall) {
            ProfileRowLabel("settings.subscription", systemImage: "bolt.fill", tint: DSColor.highlight) {
                Text(container.purchases.isPro ? "settings.subscription.pro" : "settings.subscription.free").foregroundStyle(DSColor.textSecondary)
            }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("settings-subscription")
        ProfileDivider()
        importRow
        ProfileDivider()
        workoutExportRow
        ProfileDivider()
        exportRow
        ProfileDivider()
        Button {
            Task {
                unsyncedCount = await container.sync?.unsyncedCount() ?? 0
                confirmsSignOut = true
            }
        } label: {
            ProfileRowLabel("account.signOut", systemImage: "rectangle.portrait.and.arrow.right", tint: DSColor.error, showsChevron: false)
        }
        .buttonStyle(RowPressStyle())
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
        ProfileDivider()
        NavigationLink(value: ProfileRoute.deleteAccount) {
            ProfileRowLabel("account.delete", systemImage: "trash", tint: DSColor.error)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("settings-delete-account")
    }

    @ViewBuilder private var exportRow: some View {
        if account.isExporting {
            ProfileRowLabel("account.export.working", systemImage: "square.and.arrow.up", showsChevron: false) { ProgressView() }
        } else if let url = account.exportURL {
            ShareLink(item: url) {
                ProfileRowLabel("account.export.share", systemImage: "square.and.arrow.up", showsChevron: false)
            }
            .buttonStyle(RowPressStyle())
            .accessibilityIdentifier("settings-export-share")
        } else {
            Button { Task { await account.export() } } label: {
                ProfileRowLabel(
                    "account.export", systemImage: "square.and.arrow.up", subtitle: account.exportFailed ? Text("account.export.failed") : nil,
                    showsChevron: false
                )
            }
            .buttonStyle(RowPressStyle())
            .accessibilityIdentifier("settings-export")
        }
    }
}

/// Settings > Workout: what the workout screen does on its own, the Sunday summary, and the bar and plates I own.
struct WorkoutSettingsView: View {
    let model: ProfileModel
    @Environment(AppContainer.self) private var container
    @AppStorage(WorkoutPreferences.showRirKey) private var showsRir = true
    @AppStorage(WorkoutPreferences.keepAwakeKey) private var keepAwake = true
    @AppStorage(WorkoutPreferences.restAutoStartKey) private var restAutoStart = true
    @AppStorage(WorkoutPreferences.restSecondsKey) private var restSeconds = RestDefaults.compoundSeconds
    @AppStorage(WorkoutPreferences.liveActivityKey) private var liveActivity = true

    var body: some View {
        Form {
            Section {
                Toggle("settings.workout.rir", isOn: $showsRir).accessibilityIdentifier("settings-workout-rir")
                Toggle("settings.workout.keepAwake", isOn: $keepAwake).accessibilityIdentifier("settings-workout-awake")
                Toggle("settings.workout.liveActivity", isOn: $liveActivity)
                    .accessibilityIdentifier("settings-workout-live-activity")
                    .onChange(of: liveActivity) { Task { await container.liveActivity?.preferenceChanged() } }
            }
            .workoutListRow()
            Section {
                Toggle("settings.workout.restAuto", isOn: $restAutoStart).accessibilityIdentifier("settings-workout-rest")
                Picker("settings.workout.rest", selection: $restSeconds) {
                    ForEach(Set(WorkoutPreferences.restChoices).union([restSeconds]).sorted(), id: \.self) { seconds in
                        Text(verbatim: RoutineDayView.clock(seconds)).tag(seconds)
                    }
                }
                .accessibilityIdentifier("settings-workout-rest-seconds")
            } footer: {
                Text("settings.workout.rest.footer")
            }
            .workoutListRow()
            Section { TrainingReminderToggle(picksTime: true) } header: {
                SettingsInfoHeader("reminder.training.section") { Text("reminder.training.footer") }
            }
            .workoutListRow()
            WeeklySummarySettingsSection()
            PlateSettingsSection(unit: model.unitSystem == .imperial ? .pounds : .kilograms)
        }
        .profileForm()
        .navigationTitle("settings.section.workout")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { Task { await container.syncDeviceSettings() } }
        .screenIdentifier("settings-workout-screen")
    }
}

/// Settings > AI Coach: the coach's consent, usage, memory and comments.
struct CoachSettingsView: View {
    var body: some View {
        Form { CoachSettingsSection().workoutListRow() }
            .profileForm()
            .navigationTitle("settings.coach.section")
            .navigationBarTitleDisplayMode(.inline)
            .screenIdentifier("settings-coach-screen")
    }
}

/// Settings > Privacy: meals sent to the AI, the anonymous model contribution, usage statistics and the consent record.
struct PrivacySettingsView: View {
    let model: ProfileModel
    @AppStorage(AnalyticsService.enabledKey) private var analyticsEnabled = true
    @Environment(AppContainer.self) private var container
    @State private var foodConsent: FoodConsentModel?
    @State private var asksFoodConsent = false

    var body: some View {
        Form {
            if let foodConsent {
                Section {
                    // Turning it on goes through the page that says what is sent and to whom.
                    Toggle("consent.kind.foodAISharing", isOn: Binding(
                        get: { foodConsent.isGranted },
                        set: { isOn in
                            guard !isOn else { asksFoodConsent = true; return }
                            Task { await foodConsent.decline(); await model.load() }
                        }
                    ))
                    .disabled(foodConsent.isSaving)
                    .accessibilityIdentifier("settings-food-ai")
                } footer: {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("settings.foodAI.footer")
                        if foodConsent.failed { Text("coach.consent.failed").foregroundStyle(DSColor.error) }
                    }
                }
                .workoutListRow()
            }
            Section {
                Toggle("settings.contribution", isOn: Binding(
                    get: { model.isContributing }, set: { value in Task { await model.setContribution(value) } }
                ))
                .accessibilityIdentifier("settings-contribution")
                if model.isContributing {
                    NavigationLink(value: ProfileRoute.contributionPreview) { Text("settings.contribution.preview") }
                        .accessibilityIdentifier("settings-contribution-preview")
                }
            } footer: {
                Text("settings.contribution.footer")
            }
            .workoutListRow()
            Section {
                Toggle("settings.analytics", isOn: $analyticsEnabled)
                    .accessibilityIdentifier("settings-analytics")
            } footer: {
                Text("settings.analytics.footer")
            }
            .workoutListRow()
            Section {
                NavigationLink(value: ProfileRoute.consentHistory) { Text("settings.consentHistory") }
                    .accessibilityIdentifier("settings-consent-history")
            }
            .workoutListRow()
        }
        .profileForm()
        .task { foodConsent = await container.foodConsent() }
        .sheet(isPresented: $asksFoodConsent) {
            if let foodConsent {
                FoodConsentView(model: foodConsent) {
                    // A failed answer stays on the page, which says so.
                    guard !foodConsent.failed else { return }
                    asksFoodConsent = false
                    Task { await model.load() }
                }
            }
        }
        .navigationTitle("settings.row.data")
        .navigationBarTitleDisplayMode(.inline)
        .screenIdentifier("settings-privacy-screen")
    }
}

/// Every consent decision on record, newest first.
struct ConsentHistoryView: View {
    let model: ProfileModel

    var body: some View {
        List {
            if model.consentHistory.isEmpty {
                Text("consent.history.empty").foregroundStyle(DSColor.textSecondary).workoutListRow()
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
            .workoutListRow()
        }
        .profileForm()
        .navigationTitle("settings.consentHistory")
        .navigationBarTitleDisplayMode(.inline)
        .screenIdentifier("consent-history")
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
    @Environment(\.locale) private var locale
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
                    Text(verbatim: Self.name(type, unit: unit, locale: locale)).tag(type.rawValue)
                }
            }
            .accessibilityIdentifier("settings-bar")
            if barTypeRaw == BarType.custom.rawValue {
                Stepper(value: $customBarKg, in: 0...50, step: 0.5) {
                    Text(verbatim: "\(PlateCalculatorView.format(unit == .kilograms ? customBarKg : customBarKg * 2.2046226218, locale: locale)) \(symbol)")
                }
            }
            PlateChips(plates: PlateDefaults.denominations(for: unit), symbol: symbol, owned: owned)
        } header: {
            SettingsInfoHeader("settings.section.plates") {
                Text("settings.plates.footer")
            }
        }
        .workoutListRow()
    }

    private static func name(_ type: BarType, unit: PlateUnit, locale: Locale) -> String {
        let name = switch type {
        case .olympic20: LocalizedText.text("plates.bar.olympic20", locale: locale)
        case .olympic15: LocalizedText.text("plates.bar.olympic15", locale: locale)
        case .ez: LocalizedText.text("plates.bar.ez", locale: locale)
        case .custom: LocalizedText.text("plates.bar.custom", locale: locale)
        }
        guard let weight = type.weight(in: unit) else { return name }
        return "\(name) · \(PlateCalculatorView.format(weight, locale: locale)) \(unit == .kilograms ? "kg" : "lb")"
    }
}

/// The plates I own as chips to tap on and off: lit when owned. Stored the same way the toggles stored them.
private struct PlateChips: View {
    let plates: [Double]
    let symbol: String
    @Binding var owned: String
    @Environment(\.locale) private var locale

    var body: some View {
        let selected = Set(PlatePreferences.decode(owned))
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("settings.plates.owned").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: Spacing.sm)], spacing: Spacing.sm) {
                ForEach(plates, id: \.self) { plate in
                    let isOn = selected.contains(plate)
                    Button {
                        Haptics.play(.selection)
                        var next = selected
                        if isOn { next.remove(plate) } else { next.insert(plate) }
                        owned = PlatePreferences.encode(next.sorted(by: >))
                    } label: {
                        Text(verbatim: "\(PlateCalculatorView.format(plate, locale: locale)) \(symbol)")
                            .font(DSFont.numericSmall)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                            .dsGlassChip(isOn: isOn)
                            }
                            .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("settings-plate-\(PlateCalculatorView.format(plate))")
                }
            }
            .dsGlassGroup()
        }
        .padding(.vertical, Spacing.xs)
        .dsAnimation(DSMotion.move, value: owned)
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
        .workoutListRow()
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
                    .contentShape(Rectangle().inset(by: -14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("settings.info.label")
            .popover(isPresented: $isShown) {
                VStack(alignment: .leading, spacing: 8) { info }
                    .font(DSFont.subheadline)
                    .textCase(nil)
                    .padding()
                    .frame(idealWidth: 280)
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}

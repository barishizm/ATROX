import DataKit
import DesignSystem
import SwiftUI

/// Called when a create flow is finished: the tab that started it goes back to its first screen, so nobody has to
/// press back several times.
private struct FinishCreationKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

extension EnvironmentValues {
    var finishCreation: (@MainActor @Sendable () -> Void)? {
        get { self[FinishCreationKey.self] }
        set { self[FinishCreationKey.self] = newValue }
    }
}

/// What the setup sheet creates.
enum ProgramSetupSource {
    case scratch
    case template(TemplateListModel, ProgramTemplate, useAlternatives: Bool)
}

/// The questions asked before programs are created (which days will you train, what is each day called), then a
/// "done" page that sends the user back to the Workout tab.
struct ProgramSetupSheet: View {
    let source: ProgramSetupSource
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.finishCreation) private var finish
    @Environment(AppContainer.self) private var container

    private enum Phase: Equatable {
        case questions
        case working
        case done([String])
    }

    @State private var phase: Phase = .questions
    /// `Calendar` weekdays (1 = Sunday … 7 = Saturday).
    @State private var selected: [Int]
    @State private var names: [Int: String] = [:]
    @State private var failed = false

    init(source: ProgramSetupSource) {
        self.source = source
        switch source {
        case .scratch: _selected = State(initialValue: TrainingWeek.suggested(OnboardingRules.defaultWeeklyFrequency))
        case .template(let model, let template, _):
            _selected = State(initialValue: TrainingWeek.days(for: template.days.count, chosen: model.trainingDays))
        }
    }

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }

    /// "Workout A", "Workout B" …: the weekday stands beside the name, and it can change.
    private func defaultName(_ index: Int) -> String {
        LocalizedText.text("workout.setup.names.default \(String(UnicodeScalar(UInt8(65 + index % 26))))", locale: locale)
    }

    private var sortedDays: [Int] { TrainingWeek.sorted(selected) }

    /// A template has only so many days to give; one that finds no weekday waits without one.
    private var mostDays: Int? {
        if case .template(_, let template, _) = source { return template.days.count }
        return nil
    }

    private var isReady: Bool { !selected.isEmpty && selected.count <= mostDays ?? 7 }

    var body: some View {
        NavigationStack {
            Group {
                if case .done(let created) = phase {
                    done(created)
                } else {
                    questions
                }
            }
            .workoutScreen()
            .navigationTitle("workout.setup.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if case .done = phase {
                        EmptyView()
                    } else {
                        Button("routine.action.cancel") { dismiss() }.accessibilityIdentifier("setup-cancel")
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .interactiveDismissDisabled(phase != .questions)
        .alert("routine.error.save", isPresented: $failed) {
            Button("routine.action.ok", role: .cancel) {}
        }
        .task {
            // A program from scratch starts from the days the person trains on, too.
            guard case .scratch = source, let days = await container.trainingDays(), !days.isEmpty, phase == .questions else { return }
            selected = days
        }
        .screenIdentifier("program-setup-root")
    }

    // MARK: - Questions

    private var questions: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("workout.setup.days.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    if let mostDays {
                        Text("workout.setup.days.hint.exact \(mostDays)")
                            .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    } else {
                        Text("workout.setup.days.hint.any").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    }
                    WeekdayPicker(selection: selected, idPrefix: "setup-day") { day, isOn in
                        if isOn { selected.append(day) } else { selected.removeAll { $0 == day } }
                    }
                }
                switch source {
                case .template(let model, let template, _): weekPlan(model.personalized(template))
                case .scratch: dayNames
                }
                PrimaryButton("workout.setup.create", isLoading: phase == .working) { Task { await create() } }
                    .disabled(!isReady)
                    .accessibilityIdentifier("setup-create")
            }
            .padding(Spacing.lg)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    /// Template: which training day lands on which weekday.
    private func weekPlan(_ personalized: PersonalizedTemplate) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("workout.setup.plan.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(Array(personalized.days.enumerated()), id: \.offset) { index, day in
                        HStack {
                            Text(verbatim: day.name.resolve(languageCode: languageCode))
                                .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                            Spacer(minLength: Spacing.sm)
                            Text(verbatim: index < sortedDays.count ? WeekdayNames.short(sortedDays[index], locale: locale) : "–")
                                .font(DSFont.body.weight(.semibold)).foregroundStyle(DSColor.accent)
                        }
                    }
                }
            }
        }
    }

    /// Scratch: a name for the program of each chosen weekday.
    @ViewBuilder
    private var dayNames: some View {
        if !sortedDays.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("workout.setup.names.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Card {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        ForEach(Array(sortedDays.enumerated()), id: \.element) { index, day in
                            HStack(spacing: Spacing.md) {
                                Text(verbatim: WeekdayNames.short(day, locale: locale))
                                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                                    .frame(width: 44, alignment: .leading)
                                TextField(
                                    defaultName(index),
                                    text: Binding(get: { names[day] ?? "" }, set: { names[day] = $0.clipped(to: TextLimit.name) })
                                )
                                .textInputAutocapitalization(.words)
                                .accessibilityIdentifier("setup-name-\(day)")
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Create

    private func create() async {
        guard isReady, phase == .questions else { return }
        phase = .working
        let weekdays = sortedDays
        var created: [String]?
        switch source {
        case .template(let model, let template, let useAlternatives):
            created = await model.use(template, languageCode: languageCode, useAlternatives: useAlternatives, weekdays: weekdays)
        case .scratch:
            var made: [String] = []
            let model = await container.makeRoutineListModel()
            for (index, day) in weekdays.enumerated() {
                let typed = (names[day] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let name = typed.isEmpty ? defaultName(index) : typed
                if let id = await model?.create(name: name, firstDayName: name) {
                    made.append(name)
                    if let created = model?.routines.first(where: { $0.id == id })?.days.first {
                        model?.plan.assign(dayId: created.id, toWeekday: day)
                    }
                }
            }
            created = made.isEmpty ? nil : made
        }
        if let created {
            phase = .done(created)
        } else {
            phase = .questions
            failed = true
        }
    }

    // MARK: - Done

    private func done(_ created: [String]) -> some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(DSColor.accent.opacity(0.13)).frame(width: 138, height: 138)
                Circle().fill(DSColor.accentFill).frame(width: 92, height: 92)
                Image(systemName: "checkmark")
                    .font(DSFont.icon(.huge, weight: .bold)).foregroundStyle(DSColor.onAccent)
            }
            .accessibilityHidden(true)
            VStack(spacing: Spacing.sm) {
                Text("workout.setup.done.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                Text("workout.setup.done.message")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
            }
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(created, id: \.self) { name in
                        Label { Text(verbatim: name).foregroundStyle(DSColor.textPrimary) } icon: {
                            Image(systemName: "dumbbell.fill").foregroundStyle(DSColor.accent)
                        }
                        .font(DSFont.body)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Card { TrainingReminderToggle() }
            Spacer(minLength: 0)
            PrimaryButton("workout.setup.done.button") {
                finish?()
                dismiss()
            }
            .accessibilityIdentifier("setup-done")
        }
        .padding(Spacing.lg)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .navigationBarBackButtonHidden()
    }
}

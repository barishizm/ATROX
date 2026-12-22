import DataKit
import DesignSystem
import SwiftUI

/// Ready-made programs (P034): the two that fit the user's profile first, then all of them.
struct TemplateListView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: TemplateListModel?
    @State private var failed = false
    @State private var opened: String?

    var body: some View {
        Group {
            if let model {
                list(model)
            } else if failed {
                ErrorState(message: "template.error.load") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("template.list.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("template-list-root")
    }

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }

    private func prepare() async {
        failed = false
        if let made = await container.makeTemplateListModel() { model = made } else { failed = true }
    }

    private func list(_ model: TemplateListModel) -> some View {
        List {
            if !model.recommended.isEmpty {
                Section("template.list.recommended") {
                    ForEach(model.recommended, id: \.id) { row($0, model: model, highlighted: true) }
                }
            }
            Section(model.recommended.isEmpty ? "template.list.all" : "template.list.others") {
                ForEach(model.others, id: \.id) { row($0, model: model, highlighted: false) }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .navigationDestination(item: $opened) { id in
            if let template = model.template(id: id) { TemplateDetailView(model: model, template: template) }
        }
    }

    private func row(_ template: ProgramTemplate, model: TemplateListModel, highlighted: Bool) -> some View {
        Button { opened = template.id } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(verbatim: template.name.resolve(languageCode: languageCode))
                        .font(DSFont.body.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    if highlighted {
                        Text("template.badge.fit").font(DSFont.caption.weight(.semibold)).foregroundStyle(DSColor.accent)
                    }
                }
                Text(verbatim: template.audience.resolve(languageCode: languageCode))
                    .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                Text("template.summary \(template.daysPerWeek) \(template.estimatedMinutes)")
                    .font(DSFont.footnote.monospacedDigit()).foregroundStyle(DSColor.textSecondary)
            }
            .padding(.vertical, Spacing.xs)
        }
        .accessibilityIdentifier("template-row-\(template.id)")
    }
}

/// A template opened on its own, from the program suggested on the Workout tab.
struct TemplateView: View {
    let id: String
    @Environment(AppContainer.self) private var container
    @State private var model: TemplateListModel?
    @State private var failed = false

    var body: some View {
        Group {
            if let model, let template = model.template(id: id) {
                TemplateDetailView(model: model, template: template)
            } else if failed {
                ErrorState(message: "template.error.load") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .task { await prepare() }
    }

    private func prepare() async {
        guard model == nil else { return }
        model = await container.makeTemplateListModel()
        failed = model?.template(id: id) == nil
    }
}

/// One template: who it is for, the days with their exercises (as personalized for the user) and "use this".
struct TemplateDetailView: View {
    let model: TemplateListModel
    let template: ProgramTemplate
    @Environment(\.locale) private var locale
    @State private var useAlternatives = false
    @State private var settingUp = false

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }

    var body: some View {
        let personalized = model.personalized(template)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                header
                notes(personalized)
                ForEach(Array(personalized.days.enumerated()), id: \.offset) { _, day in dayCard(day) }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .workoutScreen()
        .navigationTitle(template.name.resolve(languageCode: languageCode))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { footer }
        .alert("template.error.use", isPresented: Bindable(model).errorOccurred) {
            Button("routine.action.ok", role: .cancel) {}
        }
        .sheet(isPresented: $settingUp) {
            ProgramSetupSheet(source: .template(model, template, useAlternatives: useAlternatives))
        }
        .screenIdentifier("template-detail-root")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(verbatim: template.summary.resolve(languageCode: languageCode))
                .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
            Text(verbatim: template.audience.resolve(languageCode: languageCode))
                .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            HStack(alignment: .top, spacing: Spacing.xl) {
                WorkoutFigure(value: "\(template.daysPerWeek)", label: "workout.figure.daysPerWeek")
                WorkoutFigure(value: "~\(template.estimatedMinutes)", label: "workout.figure.minutes")
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(template.level == .beginner ? "template.level.beginner" : "template.level.intermediate")
                        .font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    Text("workout.figure.level").font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.top, Spacing.xs)
        }
    }

    @ViewBuilder
    private func notes(_ personalized: PersonalizedTemplate) -> some View {
        if personalized.replacedCount > 0 || personalized.flaggedCount > 0 || personalized.unavailableCount > 0 {
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if personalized.replacedCount > 0 {
                        Label("template.note.replaced \(personalized.replacedCount)", systemImage: "arrow.triangle.swap")
                    }
                    if personalized.unavailableCount > 0 {
                        Label("template.note.unavailable \(personalized.unavailableCount)", systemImage: "exclamationmark.circle")
                    }
                    if personalized.flaggedCount > 0 {
                        Label("template.note.flagged \(personalized.flaggedCount)", systemImage: "exclamationmark.triangle")
                        Toggle("template.note.useAlternatives", isOn: $useAlternatives)
                            .accessibilityIdentifier("template-use-alternatives")
                    }
                }
                .font(DSFont.callout)
                .foregroundStyle(DSColor.textPrimary)
            }
        }
    }

    private func dayCard(_ day: PersonalizedDay) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(verbatim: day.name.resolve(languageCode: languageCode))
                .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Card(padding: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(day.exercises.enumerated()), id: \.offset) { index, exercise in
                        if index > 0 { Divider().overlay(DSColor.separator).padding(.leading, Spacing.md) }
                        exerciseRow(exercise).padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 2)
                    }
                }
            }
        }
    }

    private func exerciseRow(_ exercise: PersonalizedExercise) -> some View {
        let shownId = useAlternatives ? (exercise.alternativeId ?? exercise.exerciseId) : exercise.exerciseId
        let target = exercise.target
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: model.exerciseName(shownId, languageCode: languageCode))
                    .font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                Text(verbatim: "\(target.sets) × " + (target.repsMin == target.repsMax ? "\(target.repsMin)" : "\(target.repsMin)–\(target.repsMax)"))
                    .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
            }
            if exercise.isFlagged, !useAlternatives {
                if let alternative = exercise.alternativeId {
                    Label {
                        Text("template.exercise.alternative \(model.exerciseName(alternative, languageCode: languageCode))")
                    } icon: { Image(systemName: "exclamationmark.triangle") }
                        .font(DSFont.caption).foregroundStyle(DSColor.warning)
                } else {
                    Label("template.exercise.flagged", systemImage: "exclamationmark.triangle")
                        .font(DSFont.caption).foregroundStyle(DSColor.warning)
                }
            } else if exercise.replacedId != nil {
                Label("template.exercise.replaced", systemImage: "arrow.triangle.swap")
                    .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        WorkoutActionButton("template.action.use") { settingUp = true }
            .accessibilityIdentifier("template-use")
            .padding(.horizontal, Spacing.md).padding(.top, Spacing.lg).padding(.bottom, Spacing.sm)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .background { WorkoutBottomFade() }
    }
}

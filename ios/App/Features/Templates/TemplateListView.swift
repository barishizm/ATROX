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
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.sm + 4) {
                if !model.recommended.isEmpty {
                    title("template.list.recommended")
                    ForEach(model.recommended, id: \.id) { card($0, highlighted: true) }
                }
                title(model.recommended.isEmpty ? "template.list.all" : "template.list.others").padding(.top, Spacing.md)
                ForEach(model.others, id: \.id) { card($0, highlighted: false) }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .navigationDestination(item: $opened) { id in
            if let template = model.template(id: id) {
                TemplateDetailView(model: model, template: template)
            }
        }
    }

    private func title(_ key: LocalizedStringKey) -> some View {
        Text(key).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
    }

    private func card(_ template: ProgramTemplate, highlighted: Bool) -> some View {
        Button { opened = template.id } label: {
            PhotoCard(
                art: template.art,
                title: template.name.resolve(languageCode: languageCode),
                subtitle: LocalizedText.text("template.summary \(template.daysPerWeek) \(template.estimatedMinutes)", locale: locale),
                detail: template.audience.resolve(languageCode: languageCode),
                badge: highlighted ? "template.badge.fit" : nil,
                titleFont: highlighted ? .system(size: 34, weight: .black).width(.condensed) : DSFont.title
            )
            .frame(minHeight: highlighted ? 236 : 168)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("template-row-\(template.id)")
    }
}

extension ProgramTemplate {
    /// Each template keeps one photograph, in the list and on its own page.
    var art: TrainingArt {
        switch id {
        case let id where id.contains("5x5") || id.contains("strength"): .deadlift
        case let id where id.contains("upper"): .push
        case let id where id.contains("ppl") || id.contains("push"): daysPerWeek > 4 ? .shoulders : .pull
        case let id where id.contains("home") || id.contains("dumbbell"): .arms
        case let id where id.contains("glute") || id.contains("leg"): .legs
        case let id where id.contains("full-body"): .full
        default: .chalk
        }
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
    /// Status and navigation bar: the photograph starts behind them.
    @State private var topInset: CGFloat = 0

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }

    var body: some View {
        let personalized = model.personalized(template)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                PhotoHero(art: template.art, topInset: topInset, opening: 200) { header }
                Group {
                    notes(personalized)
                    ForEach(Array(personalized.days.enumerated()), id: \.offset) { _, day in dayCard(day) }
                }
                .padding(.horizontal, Spacing.md)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .padding(.bottom, Spacing.lg)
        }
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
        .workoutScreen()
        .navigationTitle(template.name.resolve(languageCode: languageCode))
        .toolbar(removing: .title)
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
            Text(verbatim: template.name.resolve(languageCode: languageCode))
                .dsHero(size: 52, weight: .black).foregroundStyle(DSColor.textPrimary)
                .lineLimit(3).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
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
                .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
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

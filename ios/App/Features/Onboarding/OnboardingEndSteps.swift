import DataKit
import DesignSystem
import SwiftUI

// MARK: First program

/// What the answers lead to: a week that can be started with one touch. The recommended programs stand side by side; the
/// days below are the ones of the picture in front.
struct FirstProgramView: View {
    let model: OnboardingViewModel
    let done: () -> Void
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.isWide) private var isWide
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var templates: TemplateListModel?
    @State private var shown: String?

    private var languageCode: String { locale.language.languageCode?.identifier == "tr" ? "tr" : "en" }
    private var choices: [ProgramTemplate] { templates?.recommended ?? [] }
    private var template: ProgramTemplate? { choices.first { $0.id == shown } ?? choices.first }

    var body: some View {
        VStack(spacing: 0) {
            if let templates, let template {
                OnboardingPage(title: "onboarding.program.title", subtitle: "onboarding.program.subtitle") {
                    pictures
                    week(templates.personalized(template), chosen: templates.trainingDays)
                    TrainingReminderToggle()
                }
                footer(templates, template)
            } else {
                LoadingState()
            }
        }
        .task {
            guard templates == nil else { return }
            let made = await container.makeTemplateListModel()
            // Without a program to offer there is nothing to stop for.
            guard let made, !made.recommended.isEmpty else { return done() }
            withMotion(DSMotion.move) { templates = made }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-program")
    }

    private var pictures: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm + 4) {
                ForEach(choices, id: \.id) { choice in
                    PhotoCard(
                        art: choice.art, title: choice.name.resolve(languageCode: languageCode),
                        subtitle: LocalizedText.text("template.summary \(choice.daysPerWeek) \(choice.estimatedMinutes)", locale: locale),
                        titleFont: DSFont.numericLarge
                    )
                    // A card of fixed height that the next one looks in beside.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .containerRelativeFrame(.horizontal) { length, _ in choices.count > 1 ? length * 0.86 : length }
                    // Room for a name of two lines.
                    .frame(height: typeSize.isAccessibilitySize ? 240 : 144)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("onboarding-program-\(choice.id)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $shown)
        .scrollIndicators(.hidden)
        // Beside the question the cards must not slide over it.
        .scrollClipDisabled(!isWide)
        .disabled(model.hasProgram)
        .sensoryFeedback(.selection, trigger: shown) { old, _ in old != nil }
    }

    private func week(_ personalized: PersonalizedTemplate, chosen: [Int]) -> some View {
        let weekdays = TrainingWeek.days(for: personalized.days.count, chosen: chosen)
        return VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            ForEach(Array(personalized.days.enumerated()), id: \.offset) { index, day in
                let weekday = Text(verbatim: index < weekdays.count ? WeekdayNames.short(weekdays[index], locale: locale) : "–")
                    .font(DSFont.headline).foregroundStyle(DSColor.accent)
                let name = Text(verbatim: day.name.resolve(languageCode: languageCode)).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                let count = Text("onboarding.program.exercises \(day.exercises.count)").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.md) {
                        weekday.frame(minWidth: 40, alignment: .leading)
                        name.lineLimit(1)
                        Spacer(minLength: Spacing.sm)
                        count.lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Spacing.sm) { weekday; name }
                            VStack(alignment: .leading, spacing: 0) { weekday; name }
                        }
                        count
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
            if personalized.extraSetCount > 0 { remark("scope", Text("onboarding.program.focus \(focusNames) \(personalized.extraSetCount)")) }
            if alternatives(personalized) > 0 { remark("bandage", Text("onboarding.program.limits \(alternatives(personalized))")) }
        }
        .contentTransition(.opacity)
        .dsAnimation(DSMotion.state, value: shown)
    }

    private func remark(_ symbol: String, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: symbol).foregroundStyle(DSColor.accent).accessibilityHidden(true)
            text.fixedSize(horizontal: false, vertical: true)
        }
        .font(DSFont.subheadline)
        .foregroundStyle(DSColor.textSecondary)
    }

    private var focusNames: String {
        model.focusMuscles.compactMap(Muscle.init(rawValue:)).phrase(locale: locale)
    }

    private func alternatives(_ personalized: PersonalizedTemplate) -> Int {
        personalized.days.flatMap(\.exercises).filter { $0.alternativeId != nil }.count
    }

    @ViewBuilder private func footer(_ templates: TemplateListModel, _ template: ProgramTemplate) -> some View {
        VStack(spacing: Spacing.xs) {
            if templates.errorOccurred {
                Text("onboarding.saveError").font(DSFont.footnote).foregroundStyle(DSColor.error)
                    .accessibilityIdentifier("onboarding-save-error")
            }
            if model.hasProgram {
                PrimaryButton("onboarding.continue") { done() }.accessibilityIdentifier("onboarding-program-continue")
            } else {
                PrimaryButton("onboarding.program.start", isLoading: templates.isInstalling) { Task { await install(templates, template) } }
                    .accessibilityIdentifier("onboarding-program-start")
                Button(action: done) {
                    Text("onboarding.program.skip").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                }
                .disabled(templates.isInstalling)
                .accessibilityIdentifier("onboarding-program-skip")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.sm)
        .frame(maxWidth: 520)
    }

    private func install(_ templates: TemplateListModel, _ template: ProgramTemplate) async {
        templates.errorOccurred = false
        let names = await templates.use(
            template, languageCode: languageCode, useAlternatives: true,
            weekdays: TrainingWeek.days(for: template.days.count, chosen: templates.trainingDays)
        )
        guard names != nil else { return }
        Haptics.play(.success)
        model.programWasCreated()
        done()
    }
}

// MARK: Account

/// For someone who has answered everything without an account: what they would lose with the phone, and one touch to keep it.
struct KeepProgressView: View {
    let skip: () -> Void
    @Environment(AppContainer.self) private var container
    @State private var showsEmail = false

    private var auth: AuthFlowModel { container.authFlow }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingPage(title: "onboarding.account.title", subtitle: "onboarding.account.subtitle") {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    reason("iphone.gen3", "onboarding.account.phone")
                    reason("brain.head.profile", "onboarding.account.coach")
                    reason("camera.viewfinder", "onboarding.account.photo")
                }
                ProviderButtons(model: auth, emailTitle: "auth.welcome.email") {
                    auth.path = [.signUp]
                    showsEmail = true
                }
            }
            Button(action: skip) {
                Text("onboarding.account.skip").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            }
            .disabled(auth.isBusy || container.isLinkingGuest)
            .accessibilityIdentifier("onboarding-account-skip")
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.sm)
        }
        .onAppear { auth.clearError() }
        .sheet(isPresented: $showsEmail) { AccountSheet() }
        .modifier(GuestLinkDialogs(isActive: !container.isAccountSheetOpen))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-account")
    }

    private func reason(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.md) {
            Image(systemName: symbol).foregroundStyle(DSColor.accent).frame(width: 28).accessibilityHidden(true)
            Text(text).foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .font(DSFont.body)
    }
}

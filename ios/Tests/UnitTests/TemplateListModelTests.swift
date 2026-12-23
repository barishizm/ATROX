import DataKit
import Foundation
import Testing

@testable import ATROX

/// A template becomes programs of the week: the weekdays and the muscles of the first setup are used, not asked again.
@MainActor
@Suite struct TemplateListModelTests {
    private let user = UUID()

    private func make(focus: [String] = [], days: [Int] = []) throws -> (TemplateListModel, SwiftDataRoutineRepository, ProgramTemplate) {
        let templates = try TemplateLibrary.bundled().templates
        let upperLower = try #require(templates.first { $0.id == "upper-lower-4" })
        let rows = Set(templates.flatMap(\.days).flatMap(\.exercises).map(\.id))
        let catalog = rows.map { id in
            TemplateExerciseInfo(
                id: id, nameEn: id, nameTr: id, equipment: "barbell", movementPattern: "horizontal_push",
                primaryMuscles: [id.contains("bench") ? "chest" : "lats"]
            )
        }
        let repository = SwiftDataRoutineRepository(modelContainer: try DataStore.inMemory(), clock: { Date() })
        let profile = ProfileInput(
            firstName: "Ada", birthDate: Date(timeIntervalSince1970: 0), heightCm: 170, weeklyFrequency: max(days.count, 1),
            focusMuscles: focus, trainingDays: days
        )
        let model = TemplateListModel(
            userId: user, templates: templates, catalog: catalog, profile: profile, repository: repository,
            plan: RoutinePlanStore(userId: user, defaults: UserDefaults(suiteName: "templates-\(UUID().uuidString)")!)
        )
        return (model, repository, upperLower)
    }

    @Test func theProgramsLandOnTheWeekdaysAndKeepTheirOwnNames() async throws {
        let chosen = [2, 3, 5, 7]
        let (model, repository, template) = try make(days: chosen)
        #expect(model.trainingDays == chosen)
        let names = try #require(await model.use(template, languageCode: "en", useAlternatives: true, weekdays: chosen))
        #expect(names == template.days.map(\.name.en), "the weekday can change, so it is not part of the name")
        let programs = try await repository.all(userId: user)
        #expect(programs.count == 4)
        for (index, weekday) in chosen.enumerated() {
            let day = try #require(model.plan.dayByWeekday[weekday])
            #expect(programs.first { $0.days.contains { $0.id == day } }?.name == names[index])
        }
        #expect(model.plan.activeRoutineId != nil)
    }

    /// Three days a week and a program of four: the fourth waits without a weekday instead of being lost.
    @Test func aDayWithoutAWeekdayIsStillCreated() async throws {
        let (model, repository, template) = try make(days: [2, 4, 6])
        _ = await model.use(template, languageCode: "en", useAlternatives: false, weekdays: TrainingWeek.days(for: 4, chosen: model.trainingDays))
        #expect(try await repository.all(userId: user).count == 4)
        #expect(model.plan.dayByWeekday.keys.sorted() == [2, 4, 6])
    }

    @Test func focusMusclesOfTheProfileAddSets() throws {
        let (plain, _, template) = try make()
        let (focused, _, _) = try make(focus: ["chest"])
        #expect(plain.personalized(template).extraSetCount == 0)
        #expect(focused.personalized(template).extraSetCount > 0)
    }

    @Test func weekdayNamesFollowTheLanguage() {
        #expect(WeekdayNames.short(2, locale: Locale(identifier: "tr_TR")) == "Pzt")
        #expect(WeekdayNames.full(1, locale: Locale(identifier: "en_US")) == "Sunday")
    }
}

/// The ruler of the first screen: a real estimate for an example person, not a decoration.
@Suite struct WelcomeExampleTests {
    @Test func aHeavierSetIsStrongerInBothUnits() {
        for locale in ["tr_TR", "en_US"] {
            let example = WelcomeExample(locale: Locale(identifier: locale))
            let start = example.score(tick: example.startTick)
            #expect(start > 1 && start < 99)
            #expect(example.score(tick: example.startTick + 8) > start)
        }
    }

    @Test func itSpeaksTheRegionsUnit() {
        let locale = Locale(identifier: "en_US")
        let example = WelcomeExample(locale: locale)
        #expect(example.label(tick: example.startTick, locale: locale).hasSuffix("lb"))
    }
}

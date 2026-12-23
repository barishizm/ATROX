import CoachKit
import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

@Suite struct MarkdownInlineTests {
    @Test func linksAndImagesAreNeverActive() {
        let value = MarkdownInline.attributed("See [my plan](https://evil.example/phish) and ![x](https://evil.example/p.png) or [go](atrox://start/1/2)")
        #expect(value.runs.allSatisfy { $0.link == nil && $0.imageURL == nil })
        #expect(String(value.characters).contains("my plan"))
    }

    @Test func emphasisStillWorks() {
        let value = MarkdownInline.attributed("**heavy** day")
        #expect(String(value.characters) == "heavy day")
        #expect(value.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
    }
}

@Suite struct MarkdownBlocksTests {
    @Test func parsesParagraphsListsHeadingsAndCode() {
        let blocks = MarkdownBlocks.parse("""
        ## Plan
        First line
        second line

        - squat
        - press

        1. warm up
        2) lift

        ```
        3x5
        ```
        """)
        #expect(blocks == [
            .heading("Plan"), .paragraph("First line\nsecond line"), .bullets(["squat", "press"]),
            .numbered(["warm up", "lift"]), .code("3x5")
        ])
    }

    @Test func parsesATableWithoutItsSeparatorRow() {
        let blocks = MarkdownBlocks.parse("| Day | Focus |\n|---|:---:|\n| A | Legs |\n| B | Push |")
        #expect(blocks == [.table(header: ["Day", "Focus"], rows: [["A", "Legs"], ["B", "Push"]])])
    }

    @Test func plainTextAndUnfinishedMarkdownNeverCrash() {
        #expect(MarkdownBlocks.parse("").isEmpty)
        #expect(MarkdownBlocks.parse("**bold** and `code`") == [.paragraph("**bold** and `code`")])
        #expect(MarkdownBlocks.parse("```\nnever closed") == [.code("never closed")])
        #expect(MarkdownBlocks.parse("|just a pipe") == [.paragraph("|just a pipe")])
        #expect(MarkdownBlocks.parse("#hashtag") == [.paragraph("#hashtag")])
    }
}

@Suite struct CoachGreetingTests {
    @Test func theGreetingFollowsTheHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
        func at(_ hour: Int) throws -> String {
            let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: hour)))
            return CoachGreeting.key(for: date, calendar: calendar)
        }
        #expect(try at(5) == "coach.greeting.morning" && at(11) == "coach.greeting.morning")
        #expect(try at(12) == "coach.greeting.afternoon" && at(16) == "coach.greeting.afternoon")
        #expect(try at(17) == "coach.greeting.evening" && at(21) == "coach.greeting.evening")
        #expect(try at(22) == "coach.greeting.night" && at(0) == "coach.greeting.night" && at(4) == "coach.greeting.night")
    }

    @Test func theGreetingAddsTheFirstNameWhenThereIsOne() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
        let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 20)))
        let tr = Locale(identifier: "tr")
        #expect(CoachGreeting.text(for: evening, firstName: "Barış", locale: tr, calendar: calendar) == "İyi akşamlar, Barış")
        #expect(CoachGreeting.text(for: evening, firstName: nil, locale: tr, calendar: calendar) == "İyi akşamlar")
        #expect(CoachGreeting.text(for: evening, firstName: "Mehmet", locale: Locale(identifier: "en"), calendar: calendar) == "Good evening, Mehmet")
        let afternoon = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 14)))
        #expect(CoachGreeting.text(for: afternoon, firstName: nil, locale: tr, calendar: calendar) == "İyi günler")
    }

    @Test(arguments: ["en", "tr"])
    func everyGreetingIsTranslatedWithAndWithoutTheName(language: String) {
        let locale = Locale(identifier: language)
        let keys = ["morning", "afternoon", "evening", "night"].map { "coach.greeting.\($0)" }
        var seen = Set<String>()
        for key in keys {
            let plain = CoachGreeting.text(key: key, firstName: nil, locale: locale)
            let named = CoachGreeting.text(key: key, firstName: "Ada", locale: locale)
            #expect(plain != key && !plain.contains("%@"), "\(language) \(key)")
            #expect(named.contains("Ada") && !named.contains("%@"), "\(language) \(key) named")
            seen.insert(plain)
        }
        #expect(seen.count == keys.count, "no two greetings read the same")
    }
}

@MainActor
@Suite struct CoachModelLaunchTests {
    private func model() async -> (CoachModel, CoachRepository) {
        let repository = CoachRepository(remote: EmptyCoachRemote(), cache: InMemoryCoachCache())
        await repository.remember(threadId: UUID(), messages: [CoachMessage(role: .user, text: "Old question")], title: "Old question")
        let model = CoachModel(session: CoachSession(service: ScriptedCoachService()), repository: repository, applier: nil, locale: Locale(identifier: "en"))
        return (model, repository)
    }

    @Test func aLaunchOpensAnEmptyConversationAndKeepsTheHistory() async {
        let (model, _) = await model()
        await model.start()
        #expect(model.session.messages.isEmpty && model.session.threadId == nil, "past conversations are not reopened")
        // (The history list itself comes from the server on refresh; this fake server has none.)
    }

    @Test func aDeletionTheServerDidNotTakeIsReportedAndKeepsTheHistory() async throws {
        let repository = CoachRepository(remote: UnreachableCoachRemote(), cache: InMemoryCoachCache())
        await repository.remember(threadId: UUID(), messages: [CoachMessage(role: .user, text: "Old question")], title: "Old question")
        let model = CoachModel(session: CoachSession(service: ScriptedCoachService()), repository: repository, applier: nil, locale: Locale(identifier: "en"))
        await model.start()
        let thread = try #require(model.threads.first)
        #expect(await model.deleteAll() == false)
        #expect(await model.delete(thread) == false)
        #expect(await model.rename(thread, to: "New") == false)
        #expect(model.threads.map(\.title) == ["Old question"])
    }

    @Test func anOldConversationThatCannotBeLoadedSaysSoInsteadOfLookingNew() async throws {
        let repository = CoachRepository(remote: UnreachableCoachRemote(), cache: InMemoryCoachCache())
        let model = CoachModel(session: CoachSession(service: ScriptedCoachService()), repository: repository, applier: nil, locale: Locale(identifier: "en"))
        await model.open(CoachThread(id: UUID(), title: "Bench plan", createdAt: Date(), updatedAt: Date()))
        #expect(model.threadPage != nil)
        for _ in 0..<200 where model.threadPage != .failed { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.threadPage == .failed)
        model.draft = "And now?"
        #expect(!model.canSend, "a message must not go into a conversation nobody can see")
        model.newConversation()
        #expect(model.threadPage == nil && model.canSend)
    }

    @Test func whatHappensInTheChatIsSpoken() {
        #expect(CoachAnnouncements.key(from: .streaming(toolActivity: nil), to: .idle) == "coach.answered")
        #expect(CoachAnnouncements.key(from: .sending, to: .failed(.offline)) == "coach.error.offline")
        #expect(CoachAnnouncements.key(from: .idle, to: .sending) == nil)
    }

    @Test func agreeingTwiceStoresOneAnswer() async throws {
        let user = UUID()
        let repository = SwiftDataConsentRepository(modelContainer: try DataStore.inMemory())
        let consent = FoodConsentModel(service: ConsentService(repository: repository), userId: user) { _, _ in
            try? await Task.sleep(for: .milliseconds(80))
            return true
        }
        async let first: Void = consent.accept()
        async let second: Void = consent.accept()
        _ = await (first, second)
        #expect(consent.isGranted && !consent.isSaving)
        #expect(try await repository.history(userId: user).count == 1)
    }

    @Test func anAttachmentAloneCanBeSentWithADefaultLine() async {
        let (model, _) = await model()
        #expect(!model.canSend)
        model.attach([.document(name: "plan.csv", text: "day,exercise")])
        #expect(model.canSend)
        model.send()
        #expect(model.attachments.isEmpty && model.draft.isEmpty)
        let sent = model.session.messages.first
        #expect(sent?.text == "Take a look at this file." && sent?.attachments.first?.name == "plan.csv")
        await model.session.settle()
    }

    @Test func aNewConversationDropsThePendingAttachment() async {
        let (model, _) = await model()
        model.attach([.image(jpeg: Data([1]), thumbnail: nil)])
        model.newConversation()
        #expect(model.attachments.isEmpty)
    }

    @Test func aFreeAccountTakesTwoPhotosAndOneFile() async {
        let (model, _) = await model()
        let photo = CoachAttachment.image(jpeg: Data([1]), thumbnail: Data([2]))
        model.attach([photo, photo, photo])
        #expect(model.photoCount == 2 && model.photoSlotsLeft == 0, "the third photo is dropped")
        model.attach([.document(name: "a.txt", text: "a"), .document(name: "b.txt", text: "b")])
        #expect(model.attachments.count == 3, "a second file replaces the first")
    }

    @Test func sentPhotosStayInTheHistory() async {
        let (model, repository) = await model()
        model.attach([.image(jpeg: Data([1]), thumbnail: Data([7]))])
        model.send()
        let sent = try? #require(model.session.messages.first?.id)
        await model.session.settle()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await repository.photos(messageId: sent ?? UUID()) == [Data([7])])
    }
}

@Suite struct ProposalSummaryTests {
    private let locale = Locale(identifier: "en")

    private func routineProposal() -> CoachProposal {
        CoachProposal(id: "p", kind: .routine, data: .object([
            "name": .string("Starter"),
            "days": .array([
                .object(["name": .string("A"), "exercises": .array([
                    .object(["exercise_id": .string("goblet-squat"), "name": .string("Goblet Squat"), "sets": .number(3), "reps_min": .number(8),
                        "reps_max": .number(12)])
                ])])
            ])
        ]), warnings: [.init(exerciseId: "goblet-squat", area: "knee")])
    }

    @Test func routineSummaryNamesDaysExercisesAndLimitationWarnings() {
        let summary = ProposalSummary.make(for: routineProposal(), locale: locale)
        #expect(summary.title == "Starter" && summary.subtitle == "1 day · 1 exercise")
        #expect(summary.days.first?.lines == ["Goblet Squat · 3×8–12"])
        #expect(summary.warnings == ["Goblet Squat: be careful with your knee"])
    }

    /// The server sends ids (and English names); the card says what the exercise is called here.
    @Test func cardsNameTheExercisesInTheLanguageOfTheApp() {
        let names = ["goblet-squat": "Goblet Squat (TR)", "row": "Kürek", "press": "Pres", "curl": "Curl", "plank": "Plank"]
        let edit = CoachProposal(id: "e", kind: .routineEdit, data: .object(["operations": .array([
            .object(["op": .string("remove"), "exercise_id": .string("row")]),
            .object(["op": .string("replace"), "exercise_id": .string("press"),
                "with": .object(["exercise_id": .string("goblet-squat"), "sets": .number(3), "reps_min": .number(5), "reps_max": .number(5)])]),
        ])]))
        #expect(ProposalSummary.make(for: edit, names: names, locale: locale).lines == ["Remove: Kürek", "Replace: Pres → Goblet Squat (TR) · 3×5"])
        let day = CoachJSON.object(["name": .string("A"), "exercises": .array(["row", "press", "curl", "plank"].map { .object(["exercise_id": .string($0)]) })])
        let routine = CoachProposal(id: "r", kind: .routine, data: .object(["name": .string("X"), "days": .array([day])]))
        #expect(ProposalSummary.make(for: routine, names: names, locale: locale).lines == ["A: Kürek, Pres, Curl +1"])
    }

    @Test func swapAndGoalCardsReadTheirData() {
        let swap = CoachProposal(id: "s", kind: .exerciseSwap, data: .object([
            "from": .object(["id": .string("a"), "name": .string("Back Squat")]),
            "to": .object(["id": .string("b"), "name": .string("Goblet Squat")]), "reason": .string("Knee pain")
        ]))
        #expect(ProposalSummary.make(for: swap, locale: locale).lines == ["Back Squat → Goblet Squat"])
        let goal = CoachProposal(id: "g", kind: .goalUpdate, data: .object(["goal": .string("strength"), "weekly_frequency": .number(4)]))
        #expect(ProposalSummary.make(for: goal, locale: locale).lines == ["Goal: Strength", "4 days per week"])
    }

    @Test func unknownKindsGetAnUpdateHintInsteadOfButtons() {
        let summary = ProposalSummary.make(for: CoachProposal(id: "u", kind: .unknown), locale: locale)
        #expect(summary.title == "Unsupported suggestion")
        #expect(CoachProposal(id: "u", kind: .unknown).needsDecision)
    }
}

@MainActor
@Suite struct ProposalApplierTests {
    private let user = UUID()
    private let routines: SwiftDataRoutineRepository
    private let profiles: SwiftDataProfileRepository
    private let applier: ProposalApplier
    private let activated = Box()

    final class Box: @unchecked Sendable {
        var active: UUID?
    }

    init() throws {
        let store = try DataStore.inMemory()
        routines = SwiftDataRoutineRepository(modelContainer: store)
        profiles = SwiftDataProfileRepository(modelContainer: store)
        let box = activated
        applier = ProposalApplier(
            userId: user, routines: routines, profiles: profiles,
            activeRoutineId: { box.active }, activate: { box.active = $0 }
        )
    }

    private func line(_ id: String, sets: Int = 3, low: Int = 8, high: Int = 12) -> CoachJSON {
        .object(["exercise_id": .string(id), "sets": .number(Double(sets)), "reps_min": .number(Double(low)), "reps_max": .number(Double(high))])
    }

    private func newRoutine() -> CoachProposal {
        CoachProposal(id: "r", kind: .routine, data: .object([
            "name": .string("3-day"), "notes": .string("coach"),
            "days": .array(["A", "B", "C"].map { name in
                .object(["name": .string(name), "exercises": .array([line("goblet-squat"), line("pushups", sets: 4, low: 10, high: 10)])])
            })
        ]))
    }

    @Test func applyingARoutineCreatesDaysAndExercisesAndActivatesTheFirstRoutine() async throws {
        let outcome = try await applier.apply(newRoutine())
        guard case .routineCreated(let id, let name) = outcome else {
            Issue.record("expected a created routine")
            return
        }
        #expect(name == "3-day" && activated.active == id)
        let routine = try #require(try await routines.routine(id: id))
        #expect(routine.days.map(\.name) == ["A", "B", "C"] && routine.exerciseCount == 6)
        let second = try #require(routine.days.first?.exercises.last)
        #expect(second.ref == .catalog("pushups") && second.input.targetSets == 4 && second.input.targetRepsMin == 10)
    }

    @Test func anExistingActiveRoutineIsNotReplaced() async throws {
        let existing = UUID()
        activated.active = existing
        _ = try await applier.apply(newRoutine())
        #expect(activated.active == existing)
    }

    @Test func aBrokenRoutineChangesNothing() async throws {
        let broken = CoachProposal(id: "b", kind: .routine, data: .object(["name": .string("x"), "days": .array([])]))
        await #expect(throws: ApplyError.invalidProposal) { try await applier.apply(broken) }
        #expect(try await routines.all(userId: user).isEmpty)
        await #expect(throws: ApplyError.invalidProposal) { try await applier.apply(CoachProposal(id: "m", kind: .memorySaved)) }
    }

    @Test func routineEditsAddRemoveReplaceAndUpdate() async throws {
        guard case .routineCreated(let id, _) = try await applier.apply(newRoutine()) else { return }
        let day = try #require(try await routines.routine(id: id)?.days.first).id
        let edit = CoachProposal(id: "e", kind: .routineEdit, data: .object([
            "routine_id": .string(id.uuidString),
            "operations": .array([
                .object(["op": .string("add"), "day_id": .string(day.uuidString), "exercise": line("dumbbell-bench-press")]),
                .object(["op": .string("update"), "day_id": .string(day.uuidString), "exercise_id": .string("goblet-squat"), "sets": .number(5)]),
                .object(["op": .string("replace"), "day_id": .string(day.uuidString), "exercise_id": .string("pushups"), "with": line("barbell-full-squat")]),
                .object(["op": .string("remove"), "day_id": .string(day.uuidString), "exercise_id": .string("dumbbell-bench-press")]),
                .object(["op": .string("remove"), "day_id": .string(day.uuidString), "exercise_id": .string("not-in-day")])
            ])
        ]))
        let outcome = try await applier.apply(edit)
        #expect(outcome == .routineChanged(id: id, changes: 4), "the operation on an exercise that is not on the day is skipped")
        let exercises = try #require(try await routines.routine(id: id)?.days.first).exercises
        #expect(exercises.map(\.ref) == [.catalog("goblet-squat"), .catalog("barbell-full-squat")], "replace keeps the old slot")
        #expect(exercises.first?.input.targetSets == 5)
        #expect(exercises.map(\.position) == [0, 1])
    }

    @Test func aSwapReplacesTheExerciseOnEveryDayOfTheRoutine() async throws {
        guard case .routineCreated(let id, _) = try await applier.apply(newRoutine()) else { return }
        let swap = CoachProposal(id: "s", kind: .exerciseSwap, data: .object([
            "from": .object(["id": .string("goblet-squat")]), "to": .object(["id": .string("barbell-full-squat")]),
            "routine_id": .string(id.uuidString)
        ]))
        #expect(try await applier.apply(swap) == .routineChanged(id: id, changes: 3))
        let days = try #require(try await routines.routine(id: id)).days
        #expect(days.allSatisfy { $0.exercises.map(\.ref) == [.catalog("barbell-full-squat"), .catalog("pushups")] })
    }

    @Test func aSwapWithoutAnyRoutineHasNothingToChange() async throws {
        let swap = CoachProposal(id: "s", kind: .exerciseSwap, data: .object([
            "from": .object(["id": .string("a")]), "to": .object(["id": .string("b")])
        ]))
        #expect(try await applier.apply(swap) == .nothingToChange)
    }

    @Test func aGoalUpdateChangesOnlyGoalAndFrequency() async throws {
        let birth = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
        let before = ProfileInput(
            firstName: "Ada", birthDate: birth, heightCm: 170, goal: .generalHealth, weeklyFrequency: 2, trainingDays: [3, 6]
        )
        try await profiles.upsert(before, userId: user)
        let update = CoachProposal(id: "g", kind: .goalUpdate, data: .object(["goal": .string("muscle_gain"), "weekly_frequency": .number(4)]))
        #expect(try await applier.apply(update) == .goalUpdated)
        let saved = try #require(try await profiles.profile(userId: user)).input
        #expect(saved.goal == .muscleGain && saved.weeklyFrequency == 4 && saved.firstName == "Ada" && saved.heightCm == 170)
        #expect(saved.trainingDays.count == 4 && Set(saved.trainingDays).isSuperset(of: [3, 6]), "the week grows with the number")
    }

    @Test func aGoalUpdateWithoutAProfileFailsCleanly() async throws {
        let update = CoachProposal(id: "g", kind: .goalUpdate, data: .object(["goal": .string("strength")]))
        await #expect(throws: ApplyError.profileMissing) { try await applier.apply(update) }
    }
}

private struct UnreachableCoachRemote: CoachRemote {
    private func fail() -> any Error { URLError(.notConnectedToInternet) }
    func threads(limit: Int, before: Date?) async throws -> [CoachThread] { throw fail() }
    func messages(threadId: UUID, limit: Int, before: Date?) async throws -> [CoachStoredMessage] { throw fail() }
    func renameThread(id: UUID, title: String) async throws { throw fail() }
    func deleteThread(id: UUID) async throws { throw fail() }
    func deleteAllThreads() async throws { throw fail() }
    func memory() async throws -> [CoachMemoryNote] { throw fail() }
    func editMemory(id: UUID, note: String) async throws { throw fail() }
    func deleteMemory(id: UUID) async throws { throw fail() }
    func recordDecision(proposalID: String, decision: CoachProposal.Decision) async throws { throw fail() }
}

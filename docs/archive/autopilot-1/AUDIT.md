# App audit (autopilot, 2026-12-22)

Severity: **P0** data loss or crash, **P1** hurts the core workout loop, **P2** visible flaw, **P3** debt.
Status: open, fixed (commit), blocked, rejected (with reason).

## Baseline (commit a200ee7)

- Build for testing: succeeded, 56 s from a warm cache.
- Tests: app unit 512, StrengthKit 91, DesignSystem 42, CoachKit 85, DataKit (see PROGRESS.md), all passing.

## Bugs

| # | Sev | Finding | Evidence | Status |
|---|---|---|---|---|
| B1 | P0 | Signing in while the store holds **one** row of another user deletes **every** row on the device, including the signed-in user's own unsynced workouts. | `SyncCoordinator.activate` calls `wipeAll()` when `hasRows(notOwnedBy:)` is true. Reproduced for real: 50 workouts and 574 sets were deleted at 02:23:29 because of a single foreign profile row. Recovered from the SQLite log. | fixed (dee6517) |
| B2 | P0 | A unit test writes a profile row into the installed app's real app-group store and only soft-deletes it, which arms B1 on the developer's device. | `LocalStoreTests.appGroupContainerOpensAndPersists` | fixed (dee6517) |
| B3 | P1 | Opening the app with an expired session waits for the network before showing anything ("Loading…"). On weak gym signal that can last as long as the request timeout. | `SupabaseAuthService.restoreSession` awaits `client.auth.session`, which refreshes an expired token first. | fixed (b5fbd52) |
| B4 | P0 | If the app-group store cannot be opened (failed migration, disk full) the app silently opens a second, empty store in its sandbox. The user sees an empty account and logs into a store that is abandoned later. | `AppContainer.makeStore` | fixed (2c7b38f) |
| B5 | P1 | Supersets are not followed: after a set the "next" set and the keypad go to the next set of the same exercise, and the rest timer starts after every set of the pair. | `ActiveWorkoutModel.nextOpenSet`, `startRestAfter` | fixed |
| B6 | P1 | Removing an exercise from a running workout deletes its completed sets at once, with no confirmation and no undo. A full swipe on a set does the same. | `ActiveWorkoutView` header menu, `swipeActions` | fixed |
| B7 | P1 | The keypad's last step does not complete the set: after typing the reps the user must close it or find the small circle. | `ActiveWorkoutModel.advance` | fixed |
| B8 | P2 | UI tests write favourites and recents of the fake account into the real app's `UserDefaults`. | ILERLEME 2026-12-22 note (3) | fixed |
| B9 | P1 | Searching "bench" in the exercise library does not show Barbell Bench Press on the first screen; Bench Jump and Bench Sprint come first. The list has no sense of which exercises people do, and "Recently used" ignores the workout history. | Tour picture `Library-03`; `ExerciseSearch.rank`, `ExerciseLists` | fixed |
| B10 | P1 | A lifter with a heavy and a light day of the same lift is told it "has levelled off" while both days go up every two weeks. The text also claims "over your last 24 sessions", the number of all sessions, when the test looks at six weeks. | Tour picture `Analysis-08`; `ProgressAnalyzer.plateau`, `InsightEngine.plateau` | fixed |
| B11 | P3 | Corrected after a second look: the way to Pro is a row at the end of the Profile page, not in Settings, where people look for a subscription. The paywall itself shows name, length, price, trial, renewal, restore, Terms and Privacy. | `ProfileRootView.more`, `PaywallView` | open |
| B21 | P1 | The coach's cards show catalogue ids for changes to a program, and "Day A: 1" for a new one. | `ProposalSummary.operationLine` | fixed |
| B12 | P2 | The Calories options button is 22 × 8 pt to the touch. | Accessibility tree | fixed |
| B13 | P3 | A page's accessibility identifier replaced the identifiers of its header and footer controls. | Accessibility tree | fixed |
| B14 | P0 | A guest's progress photos stay behind when the training moves to an account; "Delete them" leaves them on disk. | second review; `ProgressPhotoStore` folders are per user | fixed |
| B15 | P1 | A guest with only a weigh-in, food or programs is merged into an account in use without a question; the weigh-in becomes the account's body weight and moves the score. | `resolveGuestLink` asked only when there were workouts | fixed |
| B16 | P1 | Leg press, hack squat and calf press count **one side** in the score, and only the exercise page says so. Logged or imported as a total they score about twice too high. | `load_convention: per_side`, seven catalogue exercises | fixed: the column says "KG/SIDE", the import asks; sets logged before are unchanged |
| B17 | P1 | An import rebuilds the score history with today's body weight for every past day and drops the other reference groups and everything older than two years. | `ScoreService.rebuildHistory` | fixed |
| B18 | P1 | The same file read in another time zone is imported twice. An assisted dip becomes a full dip. | `WorkoutImporter.duplicates`, `ExerciseMatcher` | fixed |
| B19 | P2 | After a merge two rows claim to be the record; after a failed record rebuild an import looks failed and cannot be taken back; the export file is an old one on the second tap. | second review | fixed |
| B20 | P2 | The coach's "Applied" bar has 19 pt buttons, and its container hid their identifiers. | UI test | fixed |
| B22 | P1 | No alert at the end of a rest when the workout is minimised or the set was finished from the Lock Screen: only the open workout screen scheduled it. | `scenePhaseChanged` was called from `ActiveWorkoutView` | fixed |
| B23 | P2 | The "next workout" of the widget is always the first program on rest days, because templates make one program per day. | `TodayModel.resolvePlan` | fixed |
| B24 | P0 | "Continue without an account" was not on the page real people reach (`AuthAccountView`); only UI tests opened the page that had it. | Real launch without test flags | fixed, with a test on the real path |
| B25 | P0 | Search for packaged foods finds nothing: `cgi/search.pl` answers 503 (5 of 5), and `try?` turned that into an empty list. | `curl`, 22 Dec 12:44 | fixed: `search.openfoodfacts.org`, errors are shown |
| B26 | P2 | The Lock Screen could keep showing a finished set: a sync asked for during another returned before it was on screen, and the system may suspend the process then. | `LiveActivityCoordinator.requestSync` | fixed |
| B27 | P2 | About 60 animations ignored Reduce Motion. | `withAnimation`, `.animation(_, value:)` | fixed, SwiftLint rule `raw_animation` |
| B28 | P1 | The page "Restoring your data" covers the app during every retry of a first restore that could not finish, until the request times out; on a good connection it flashes for one frame. | Recording, frames at 26.488 and 81.097 | fixed |
| B29 | P1 | Progress of an exercise without weight is a flat zero; its workouts read "0 kg". | `HistoryMath.ExercisePoint` had no repetitions | fixed |
| B30 | P2 | "Delete all" conversations closes the list as if it had worked when the server was not reached. | `CoachModel.deleteAll` | fixed |
| B31 | P1 | Fourth review: a packaged search for "İçim" finds nothing (lowercased to i + U+0307); "Best set" without weight is the first set of the latest session; a food typed or searched while another day is open goes to today; Analysis opened during the first calculation shows an unscored figure and keeps it. | reviewer, code paths | fixed, each with a test |
| B32 | P2 | Fourth review: the restore page skipped for a second account; "0 × 9" in the live workout; an extra tap to leave after logging from search; the photo flow after subscribing relied on a fixed delay; swipe locks where nothing can be lost; thumbnails read for 60 days of foods. | reviewer | fixed |
| B33 | P2 | "Finish" shows an empty workout before the summary; the XP card slides in later. | Recording at 156.82 | fixed |
| B34 | P1 | The diary and streak stay on yesterday after midnight; a fast ends on one tap; water is always in ml; a double tap saves twice. | Code reading | fixed |
| B35 | P2 | Social, ranking, plans, coach memory and conversations stay empty when the server is not reached; consent waits without end. | Code reading | fixed |
| B36 | P2 | Missing labels and values; the coach's answer is not announced. | Code reading | fixed |
| B37 | P1 | An unknown barcode is an error; a recipe goes to today while another day is open; the target ignores the answered activity; "12,5" is misread. | Code reading | fixed |
| B38 | P1 | The check mark logs 0 kg × 0; a new unit does not reach a running workout; a workout left open is only noticed at launch; warm-ups give existing sets new ids; "trained today" outlives midnight in the widget. | Code reading | fixed |
| B39 | P1 | `String(localized:locale:)` keeps the phone's language, so about 40 texts ignored the language picked in the app. | Test: English text for a Turkish locale | fixed, `LocalizedText` everywhere |

## User experience

| # | Sev | Finding | Status |
|---|---|---|---|
| U1 | P1 | No use without an account. Contradicts App Review 5.1.1(v) and puts a sign-up wall in front of a feature that works offline. | fixed |
| U2 | P1 | After sign-up, the first screen of the app is a second full-screen questionnaire ("Part 2 of sign-up", food). Eleven questions, two consents and the sign-up come before it. | fixed |
| U3 | P1 | A lifter coming from another app starts at zero: no import. The export is JSON only. | fixed |
| U4 | P2 | The bar of a minimised workout shows neither the rest countdown nor what comes next. | fixed |
| U5 | P2 | Large numbers have no grouping ("−3255 kg"), signs read "+0 %". | fixed |
| U6 | P2 | Pushed pages and the filter sheet still use the system's glass buttons and material, next to flat pages (decision 16d). | fixed except the back button |
| U7 | P2 | Light appearance: most screens force a black ground, so the setting changes little. Seen: the first screen had a black title on black. | fixed |
| U9 | P2 | The exercise score page's distribution chart is unreadable: level labels overlap ("DEVINTADV"), "Median" sits on the axis value, the marker's label is cut to a blue bar. It repeats what the dot field above it says. | fixed (list in kilograms) |
| U8 | P2 | The coach's first consent screen says "a third-party AI service"; the name (DeepSeek) is behind "Read the details". App Review 5.1.2 asks who gets the data before it is sent. The short screen was the user's decision (2026-12-15, see BLOCKED X2). | blocked |
| U10 | P1 | At accessibility text sizes the coach's consent text lies under its buttons, calendar days break in two, "How did it feel?" runs letter by letter, each set takes four lines. | fixed |
| U11 | P2 | No way to set how long to rest after an exercise outside the program editor. | fixed |
| U12 | P2 | Turkish pages say "1 h 04 min", "e1RM", "+10 %". | fixed |
| U13 | P1 | A paywall opened from a feature has no Close button and stays after subscribing. | fixed |
| U14 | P2 | The Search tile of the add-food page does nothing; "Most logged" is a fixed list; with the keyboard open one and a half results fit. | fixed |
| U15 | P2 | The photo offer shows a gradient as a stand-in for a dish and "a range of powerful benefits". | fixed |
| U16 | P3 | Two names for one thing: "Log in"/"Sign in", "Şimdilik geç"/"Şimdilik atla", "Güç"/"Kuvvet" for the same goal, 18 in all. | fixed |
| U17 | P2 | Workout, Analysis and Profile show untrue content for 0.1 s when first opened ("Pick a day", an unscored figure, zeros), then the real one. | fixed |
| U18 | P2 | Food forms and the custom exercise form lose what was typed on a stray swipe. | fixed |
| U19 | P2 | "pull up" did not list Pullups first. | fixed |

## Debt

- `PlanQuizView`, `PlanQuizModel` and `PreSignupAnswers` belong to a route nobody opens. About 200 strings are not used either.
- Tests that read identifiers under `workout-keypad`, `nutrition-meals` and `muscle-groups` hit the same problem as B13.
- `ActiveWorkoutModel.cards` is rebuilt for every access; each completed set saves and re-reads the whole workout. To measure.
- 95 deferred notes in `ERTELENENLER.md` describe finished work; they are history, not a to-do list.

## Not checked yet

VoiceOver order by hand, landscape, a long flow with Reduce Motion on, behaviour without a network on every tab.

# Autopilot decisions

Decisions made during the autopilot run (started 2026-12-22 02:20). Product decisions the user already settled live in
`00-KARARLAR.md`; those win. Anything that would contradict them goes to `BLOCKED.md` instead of being changed.

The run is over. Its brief and reports (`AUTOPILOT.md`, `AUDIT.md`, `PROGRESS.md`, `REPORT.md`) were removed on 2026-12-23;
read them with `git show 18dc082:docs/<file>`.

| # | Decision | Reason |
|---|---|---|
| A1 | Work in the existing worktree on a new `autopilot` branch cut from `a200ee7` (the open redesign, PR #133). | AUTOPILOT.md asks for the branch; the redesign is the newest state of the app and is not merged yet. |
| A2 | Run tests locally, although the standing rule is "tests run on CI". | AUTOPILOT.md says "build and run all tests" and "never push", so CI cannot be the gate for this run. |
| A3 | One simulator booted at a time: iPhone 14 by default, iPhone SE and iPhone 18 Pro Max only for size checks. | Standing rule of the project plus 8 GB of memory. |
| A4 | Hosted Supabase projects are never written to. Server changes are written and tested locally, then listed in `BLOCKED.md`. | "Build and test it locally only", "never deploy". |
| A5 | The brief is treated as verify, fix and polish, not rebuild. | Design system, backend, StoreKit 2, TR/EN, privacy manifest and legal drafts already exist (see REPORT.md). |
| A6 | The simulator's app data is copied before every test run (`tools/autopilot/test.sh`). | A test run triggered a wipe of the debug account on the first cycle (AUDIT B1). |
| A7 | Settled by the user, not to be changed in this run: tab order and launch tab (Calories), the icon-only tab bar, Start → day page (`Set Ekle` flow), Calories colours (16a), the purple e1RM chart (16c), the anatomy figure and level colours, Analysis card ground and `TextTabs`, the coach's handwritten greeting, the mascot and XP, no recovery/fatigue estimate. | `docs/superpowers/specs/2026-12-22-app-redesign-design.md`, "Dokunulmayanlar". |
| A8 | The accessibility audit test measures a reported contrast problem on the element's pixels before it fails, skips what is not on screen, and does not judge the size of the muscles on the anatomy figure. | Collected in full, the audit reported about 60 "contrast failures", white on black included, and most of them on tabs that are not visible. The rule is still 4.5:1, now measured. Every muscle has a full-size row under the figure. |
| A9 | Plate-loaded machines keep counting one side; the app now says so where the weight is typed and asks when importing. | The model was trained with that convention (`per_side`); changing it would change scores and needs retraining. |
| A10 | An account that is in use is never mixed with a guest's rows without a question; the answers to the first questions alone are dropped. | A stray weigh-in changed the account's score. |
| A11 | "Set done" on the Lock Screen is only offered for a set that has reps, and carries the set it was drawn for. | A tap on an outdated Lock Screen must not log a different set. |
| A12 | No animation library is added. The user suggested 14 repositories (22 Dec, 10:55): 13 are for the web or Python and would need a web view; `airbnb/lottie-ios` (Swift, Apache-2.0) is the only one that fits. | Lottie needs animation files and the mascot exists only as still pictures. Worth adding the day the mascot is delivered as Lottie files. Remotion or Motion Canvas suit a promotional video made outside the app. |
| A13 | Without a weekly plan the next workout is the day after the last one trained, within its program or among one-day programs made together. "The day trained longest ago" was tried and removed. | The second rule hid days never trained and brought back one-off days (third review). |
| A14 | The design half of `Appllama/appllama-skills` (suggested by the user, 22 Dec, 12:15) is used as a checklist: counts for hues, radii, emoji, gradients and labels; one-way doors; motion only with a purpose; flows judged on a recording. Its code is for React Native and is not used. | The rules carry over to SwiftUI. Where they contradict a decision (labels under tabs, one accent on Calories), the decision wins. |
| A15 | The page that introduces photo logging stays, although it is a step before the paywall. | `00-KARARLAR.md`, table in section 2: "Kilitli (Pro tanıtım ekranı)". It now shows a real dish and what the feature does. |
| A16 | A set without repetitions cannot be completed, in the workout or in the history; an exercise added to a past workout without any earlier numbers gets open sets. | 0 kg × 0 counted as a finished set. One tap still logs a set that has numbers. |
| A17 | The run ended on 22 December at the owner's request, before the 24 hours of `AUTOPILOT.md`. | "24 saatlik iş bitebilir artık." |

## Second run: UI and motion (started 2026-12-22 18:05)

| # | Decision | Reason |
|---|---|---|
| B1 | The clock of this run starts at 18:05 on 22 December, not at the start of the first run. | It is a new mission with a new AUTOPILOT.md. |
| B2 | Continue on the existing `autopilot` branch (head of the open PR #134); commits stay local. | AUTOPILOT.md names the branch and forbids pushing. |
| B3 | Tests run locally, one simulator at a time (A2 and A3 still hold). | "Build, run tests" and "never push". |
| B4 | A7 (what the user settled) still holds: tab order, icon-only tab bar, Set Ekle flow, Calories colours, purple chart, anatomy figure, `TextTabs`, handwritten greeting, mascot. | Those are the user's decisions, not open design questions. |
| B5 | Tests and tours run on their own simulator ("ATROX Autopilot iPhone 14"), never on the one with the user's debug account. | A tour started at 18:42 drove the real store: iOS launched the freshly installed app in the background without arguments just before the test launch, and that process stayed. It saved a 41-second workout there (BLOCKED X10). |
| B6 | Durations and curves come from `DSMotion` (press 0.15, state 0.2, move 0.35, draw 0.7, celebrate, loop); a SwiftLint rule rejects curves written by hand in the app. | About 50 hand-written curves with almost the same values. |
| B7 | A haptic is played for what a tap really did: success only when the set gets done, selection for keypad digits, one pattern per tap. | The success tap also came when an empty set only opened the keypad, and twice for a record. |
| B8 | The keypad is a `Grid`, not a `LazyVGrid`. | Lazy cells ignore the panel's transition: on the recording the keys appeared in place and the panel slid in behind them. |
| B9 | The two SwiftUI skills the user suggested are read and distilled into DESIGN.md; the agents-never-sleep harness is not used, only its "park, don't ask" idea. | AUTOPILOT.md already defines the loop. |
| B10 | The next set keeps its plain ring. A check mark inside it was tried and removed. | It drew itself twice when tapped and read as "already done". |
| B11 | The look is built anew ("night gym"): photographs, graphite surfaces lit from above, a glowing blue main button, a floating tab bar whose selected tab carries its name. It replaces the flat black look of 16b and 16d, and B4 where they collide (icon-only tab bar, 100-dot score on Today). | The owner, 22 Dec 19:45: nothing had visibly changed, "build something beautiful, from scratch if you like". |
| B12 | The photographs are generated with Higgsfield (nano_banana_3), 14 pictures, paid with credits the owner already had: eight training days, dumbbells in chalk, four meals; a coach portrait was made and is not used. Nobody in them is a real person. | Allowed by the owner ("istersen higgsfield falan da kullanabilirsin"). No stock licence to track. |
| B13 | A training day gets its picture from the muscles it works, assigned per program. | "Legs" shows a squat whatever the day is called, and a day looks the same on every page. |
| B14 | The coach's pages show weights, not a person. | The coach is an AI; a portrait would suggest a human trainer. |
| B15 | In the live workout every exercise is its own card, with its picture. The log keeps its columns and its one-tap check. | Easier to find the exercise at arm's length; logging takes no more taps than before. |
| B16 | On a short page the four meals are one row to swipe through. | Two rows did not fit on an iPhone SE. |
| B17 | Picture cards do not zoom into their page (`navigationTransition(.zoom)`); tried and removed. | The opened page was missing from the accessibility tree, and a quick pull at the top of the list closed it. |
| B18 | In the light appearance the clock and battery are white while a photograph lies behind them; the overlay window of the celebrations draws them. | The shell is our own container, so `toolbarColorScheme` does not reach the status bar. |
| B19 | Words on a photograph stand there from the first frame; only the picture settles. | DESIGN, Motion: a screen opens complete. The words arriving late cost reading time on every visit. |
| B20 | The muscle rows under the figure open the muscle's page, like tapping the figure does. | They looked like a list and did nothing; the page could only be found through the figure. |
| B21 | List rows take their light from one screen-tall gradient; exercise pictures from the catalogue are cooled and darkened to the same scene as the photographs. | A list lit row by row looked striped, and bright studio pictures broke the dark page. |
| B22 | A program is edited on its photograph: the name in the picture, days as picture rows, the week as seven cells. | It was the last page that still looked like a form. |
| B23 | A second set of ten photographs (Higgsfield, 7.5 of the credits the owner already had). Two days of one program that train the same muscles wear different pictures; every picture carries a focus point, so cards never cut off a head. | The same eight pictures came back on every page. |
| B24 | A lift's chart is scaled to its own values, never closer than a tenth of the value; totals keep their zero. | From zero, 2.5 kg more on the bar was a flat line. The minimum span keeps half a kilogram from looking like a leap. |
| B25 | Onboarding answers stand on the button, the photograph keeps the top. First and last name share a row. | The title jumped with every step, and on an iPhone SE the second field was behind the keyboard. |
| B26 | One selected style for chips: filled with the text colour. | Library, filter sheet and plates each had their own. |

## Release mission (started 2026-12-23 01:30)

| # | Decision | Reason |
|---|---|---|
| C1 | Onboarding asks for one best set again and reveals the first Strength Score. This reverses the earlier "best sets are not asked". | The score is what no other app shows; without a set the new user reached the diary without ever seeing it. One set, one ruler, and "I don't know yet" is always there. |
| C2 | Pro is offered once, right after the first score, and closes with one tap. | Most trials start on the first day; the offer comes after the app has shown what it does, not before. |
| C3 | Guests can buy and restore Pro. The purchase carries no account token; the account opened later claims it. | App Review 5.1.1(v): a purchase that is not tied to an account must not require one. |
| C4 | The paywall keeps the plans and the button in view, shows what happens on which day of the trial and offers a reminder two days before it ends. The comparison lists only what is really limited. | "Advanced share cards" was advertised and never gated. |
| C5 | An Undo beats the deletion this device itself sent; a deletion made on another device still wins. The device remembers the last 500 deletions it sent. | Undo was reversed by the next sync. No schema change was needed. |
| C6 | The progression count starts again at a deload. | The lighter session counted as a setback, so the engine kept cutting the weight. |
| C7 | The app names a coach conversation, not the server. | A first answer that was stopped or retried opened a second conversation. |
| C8 | A stopped coach answer counts as a message once text has arrived, and its cost is estimated. | Stopping early gave free answers and hid their cost from the daily spend cap. |
| C9 | The shared weekly count starts on Monday 00:00 UTC. | The server does not know a profile's time zone; a fixed week keeps the ranking the same for everyone. |
| C10 | The mascot is a rig: the existing pictures are cut into layers by `tools/mascot/build_rig.py` and drawn in a `Canvas` that follows the clock (blink, look, wink, a rep, a bite, a snore, a swaying flame). No Lottie, no Metal shader, no Higgsfield credit. | One character, one art style, no dependency; the Metal toolchain is not installed here and may be missing on CI. BLOCKED X7 is no longer needed. |
| C11 | The workout summary is a story: one large total (with an "about as heavy as" comparison, shown only within 10 %), records, what the workout did to the Strength Score, XP, then the details. Done and Share sit in a dock at the thumb. | The most valuable moment showed four equal boxes and neither the score nor sharing. |
| C12 | Share cards have styles. Photo and Night are free; Muscles and Clear (transparent, to lay over one's own photo) are Pro (`advancedShareCards`). | Free cards carry the app's name into the world, so the best-looking one stays free; the gate existed in the code with nothing behind it. |
| C13 | Lift goals: up to three estimated-1RM targets, set from Today or an exercise's score page, kept on the device like the weekly plan (`LiftGoalStore`). Progress is free; the date it comes within reach is Pro (`forecast`) and the lock is shown only when there is a date behind it. A goal reached in a workout is celebrated in its summary. | A reason to come back between workouts, built on the score. No server change needed; syncing goals would need a migration (BACKLOG). |
| C14 | The Today score card reloads when the score itself changes, and day photographs wait for the catalog. | The card showed the score from before the last workout until something else was saved; on a first launch every day wore the same picture. |
| C15 | The trial reminder follows StoreKit: put back whenever a renewing trial is seen, taken back only on a definite "will not renew", kept through a sign-out. | An independent review found that a cold or offline start deleted it, so the promise on the paywall could be broken. |
| C16 | The first score is the overall score of all reported lifts, and the summary compares the overall score only when it is made of the same movement patterns. | Showing the best lift as "your Strength Score", or a new pattern as a loss, contradicted the Today page. |
| C17 | A month and a year can be watched as a story (`RecapStoryView`): days, weight moved, favourites, biggest step, muscles, score, then a share card. Offered on Today from 15 December to 15 January and in the first five days of a month, always in the history. Free; the Pro share styles stay Pro. | The one thing people send to friends from such an app; it costs no server work and brings the year's training back to the user. Pages wait under Reduce Motion and VoiceOver. |
| C18 | The rest can be opened large (`RestStageView`): a ring of sixty marks, the set that follows and the plates to load. Opened from its bar, never by itself. The check of a set is drawn (`SetCheck`) and a light runs over the line once; a record's light is gold. | The rest is the time in which people look at the phone; the plates are the question they have then. Logging a set still takes one tap. |
| C19 | The app opens on Workout, or on Calories for who left it there (`AppTab.start`). The order of the tabs stays as the user settled it. This changes the launch tab of A7. | Setup now ends with the first Strength Score; landing on an empty calorie diary broke that thread. To go back: return `.nutrition` in `AppTab.start`. |
| C20 | Photo cards grow into the page they open (`ZoomLinks`) and the card's photograph stands there until the page has loaded. The launch mascot stays until the first page is drawn and then leaves (`LaunchCurtain`). The pages of the main tabs are built shortly after launch. Tabs change with a short move from the side of their icon. Charts draw themselves once when first seen (`chartDrawsIn`). | Every black in-between screen in the films is gone. |

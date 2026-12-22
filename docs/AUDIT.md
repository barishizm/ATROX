# ATROX visual audit, second run (22 December 2026)

What was looked at: the 133 "before" pictures (iPhone 14, dark, English) in `~/Downloads/ATROX-autopilot-2/before/`, and
the SwiftUI source behind them. Nothing was built or run for this audit. Line numbers
and counts are those of commit `a1936b1`; files changed after it have moved a little. The first run's audit is in
`docs/archive/autopilot-1/AUDIT.md`.

How to read it:

- Paths are relative to `ios/App/Features/` unless they start with `Packages/` (then `ios/Packages/`) or `Sources/`
  (then `ios/App/Sources/`).
- Sizes are points, measured on the pictures, so give or take 2 pt. Contrast ratios are measured on pixels
  (brightest text against the median ground) and are approximate.
- Everything was seen in a picture unless the row says **[code]** (read in the source, not pictured) or **[guess]**.
- Severity: 5 = slows down or confuses logging a set; 4 = hurts a main flow, or misleads; 3 = visible inconsistency;
  2 = polish; 1 = detail. Effort: 1 = a few lines; 2 = one view; 3 = one screen; 4 = several screens; 5 = a rebuild.
- What the owner has settled (`DECISIONS.md` A7 and B4, `00-KARARLAR.md` 16a to 16d) is not questioned. Where a finding
  touches it, the fix stays inside it.

## The 5 systemic problems

### S1. The next action is not the clearest thing on the screen

At least 6 main screens. The live workout marks the set to do now only by the colour of a 28 pt ring (LiveWorkout-01).
With 3 of 3 sets done, the largest control is "Add exercise" and Finish is still plain text in the corner
(Bodyweight-03). The summary ends in a text-only "Done" at the top right (LiveWorkout-10). "Start workout" on Today opens
a page with a second start button (Workout-01, then Workout-06). The main action of a program day row, a tap, has no
visible sign (Workout-06). In the coach's proposal, Apply, Edit and Reject have the same size and shape (Coach-04).

Rule to adopt: one filled button per state, at the bottom, and it is always the next thing to do.
Findings: F01, F02, F06, F09, F10, F11, F34.

### S2. Two of everything: buttons, cards, headers

- **Buttons:** 49 calls to `PrimaryButton`/`SecondaryButton` (rounded rectangle, radius 14,
  `Packages/DesignSystem/Sources/DesignSystem/Components/Buttons.swift:10`) against 23 calls to
  `WorkoutActionButton`/`WorkoutQuietButton` (capsule, `Workout/WorkoutStyle.swift:84`, `:127`), plus at least 5 made by
  hand (rest primer, recipe page, live "Add exercise", coach consent, proposal card). "Create an account" is a capsule in
  GuestInside-01 and a rounded rectangle in GuestInside-05.
- **Cards:** 7 files with a `List` or `Form` use `workoutListRow()`; about 20 do not. Those fall back to the system grey
  `#1C1C1E`, or clear the row themselves. In Workout-10 the grey list sits right under a `#1E2026` card with a hairline.
- **Headers:** 13 `WorkoutSectionTitle` (white headline), 21 raw `Section("…")` (small system grey, inset 36 pt against
  16 pt for the cards), a `SectionHeader` in the design system with no uses at all, and condensed `title2` heads on Today,
  the recipes and the score method.
- **Switches:** 7 `CapsulePicker`, 4 system `.segmented`, 1 `TextTabs`, for the same job.

Findings: F17, F18, F27, F34, F37.

### S3. The same set is written five ways

| Where | Text |
|---|---|
| Live, "previous" (LiveWorkout-01) | `72.5 × 7` |
| Exercise history (Library-11) | `72.5 kg × 7 @ 2 RIR` |
| Workout detail (Workout-12) | `125 kg × 4  RIR 2` |
| Program day (Workout-06) | `3 × 5–8 · 2 RIR` (3 **sets**) |
| Score page (Library-08) | `3 × 97.5 kg` (3 **reps**) |

The last two are the dangerous pair: "3 ×" means sets on one page and reps on another. Words drift the same way: "Add
set" and "Add Set", "Add exercise" and "Add Exercises"; an empty value is `—`, `–` or `--`.
Findings: F12, F19, F50.

### S4. Secondary text is too dim to read in a gym

At least 11 measured places are under 4.5:1. Placeholders: coach 2.23, library search 2.43, food search 2.45. Onboarding
subtitles over the art: 2.50, 2.81, 2.96, 3.18, 4.01. The finish prompt: 3.17 to 4.26. The rest time in the exercise menu:
3.69. Coach navigation icons: 4.36. The token itself (`textSecondary` `#B0B4BD`) is fine on black; the failures come from
the system placeholder colour, from glass, and from art without enough shade.
Findings: F06, F14, F15, F24, F49.

### S5. Space and size do not follow the scale

- The large number has 6 sizes: 36, 40, 44, 52, 64 and 72 (16 `dsHero` calls), with no named token. The one overall score
  is 34 pt in Analysis, 64 on Today and 72 on the exercise score page.
- In `Features` there are about 50 `.font(.system(size:))`, 24 literal `spacing:` values, 16 sums such as
  `Spacing.sm + 2`, and 6 literal corner radii.
- The result is loose where it should be tight, and cut where it should be loose. The live log shows about 1.7 exercises;
  the program day header takes about 400 pt; one weekly card is 520 pt tall for one number and one sentence. Meanwhile
  content is sliced under the pinned switch (Workout-02, Analysis-02 to 04), and the tab bar fade darkens the bottom of
  blue buttons (Nutrition-07, Onboarding-19).

Findings: F03, F13, F21, F28, F29, F35, F41, F43.

## Findings, worst first

Sorted by severity; within a level roughly by flow, with the live workout first.

| ID | Screen (picture) | What is wrong | Why it matters to a lifter | Suggested fix | Source | Sev | Eff |
|---|---|---|---|---|---|---|---|
| F01 | Live workout (LiveWorkout-01, LiveWorkout-07, Superset-03) | The set to do now differs from the others only by the blue, slightly bolder ring at the far right. Its number, boxes and text are the same as for sets that are two exercises away. | Between sets the phone is an arm's length away. The eye has to scan six identical rows to find one ring. | Give the current row a `surface` band across the full width, and its set number in accent. Take the filled boxes away from later sets (hairline or no box) so only the current ones look like input. | `Workout/ActiveWorkoutView.swift:332-363`, `:415-431`, `:437-449` | 5 | 2 |
| F02 | Live workout, all sets done (Bodyweight-03) | At 3 / 3 sets the screen has no primary action. Finish is the same 17 pt text as at 0 / 3; the largest control is the outlined "Add exercise". | The last thing to do in every workout is a small target in the corner hardest to reach with one hand. | When every set is done, pin a filled "Finish workout" button at the bottom. Keep the corner button for finishing early. | `Workout/ActiveWorkoutView.swift:672-685`, `:178-193` | 5 | 2 |
| F03 | Live workout (LiveWorkout-01) | About 1.7 exercises fit. Rows step by 58 pt (52 + 3 + 3), there is about 45 pt above the first exercise and about 50 pt between exercises, and the two-line suggestion repeats the numbers that are already in the boxes. | The next exercise, and often the current one's last set, is off the screen: scrolling with tired hands. | Row inset 0 (rows keep 52 pt), 24 pt between exercises, 8 pt above the first. Cut the suggestion to one line that says only what is new, such as "+1 rep on last time". | `Workout/ActiveWorkoutView.swift:145-152`, `:365`, `:504` | 4 | 2 |
| F04 | Live workout, scrolled (LiveWorkout-07, Superset-03) | SET / PREVIOUS / KG / REPS / RIR is an ordinary row that scrolls away under the pinned exercise name. In LiveWorkout-07 the row reads `3 · 72.5×5 · 72.5 · 6 · 2` with no heads. | Five numbers without names, and the grey 2 (RIR) is easily taken for something else. | Put the column heads inside the pinned section header. | `Workout/ActiveWorkoutView.swift:152`, `:174-176` | 4 | 2 |
| F05 | Superset, live (Superset-03, Superset-04) | A superset is two separate blocks with a small "Superset with X" caption. After a set the ring jumps about 380 pt down to the other block. The program day page shows the same pair with a blue bar and a "Superset A" chip (Superset-01). | Alternating between two lifts is where a lifter most needs to see what comes next; here it can be off the screen. | Reuse the program day's blue bar and letter in the live log, close the gap between the two blocks, and scroll so the current row of either block is visible. | `Workout/ActiveWorkoutView.swift:256-261`; `Routines/RoutineDayView.swift:277-279`, `:301-308` | 4 | 3 |
| F06 | Finish prompt (LiveWorkout-09, Bodyweight-04) | The prompt is a glass bubble hung from the top right corner over the live log. Its message measures 3.2 to 4.3:1, and Save and Discard have the same size and shape. | One of the two buttons deletes the workout. Hard-to-read text next to a twin button invites a mistake. | A flat bottom sheet (`flatSheet`), opaque: title, message, filled "Save workout", quiet "Keep training", and Discard last as plain red text. | `Workout/ActiveWorkoutView.swift:675-682`, `:583-598` | 4 | 2 |
| F07 | Rest bar (LiveWorkout-05, LiveWorkout-07) | The bar shows the time and three equal pills, but not what comes next. −15, +15 and Skip weigh the same; the progress line is 3 pt. | During rest the only question is "what do I lift next, and with how much?". The answer is somewhere in the list. | Add one line under the clock: "Next: Bent Over Barbell Row, 62.5 kg × 6". Make −15 / +15 quieter than Skip. | `Workout/RestTimerView.swift:12-42` | 4 | 2 |
| F08 | Summary (Bodyweight-05, LiveWorkout-10, LiveWorkout-11) | A short workout gets a large amber "−2,662.5 kg (−67%)" as its loudest colour, with "Set difference: −9" below. Amber is the app's warning colour. | A deload or a cut-short day is reported as a fault, right after training. | Show the difference in the neutral text colour at `numericMedium` and keep green for gains. Say it once: "3 sets, 9 fewer than on Dec 15". | `Workout/WorkoutSummaryView.swift:142-159`, `:232-238` | 4 | 1 |
| F09 | Summary (LiveWorkout-10, LiveWorkout-11) | The only way out is a small "Done" at the top right. The page scrolls for more than one screen and ends without a button. | The screen cannot be swiped away (`interactiveDismissDisabled`), so the exit has to be obvious. | A pinned filled "Done" at the bottom, over the same fade the program day uses. | `Workout/WorkoutSummaryView.swift:32-46`, `:49` | 4 | 1 |
| F10 | Today (Workout-01) and program day (Workout-06) | "Start workout" with a play icon starts nothing: it opens the day page, where "Start live workout" with a timer icon waits. Two blue start buttons, two icons. | It looks as if the first tap failed. | The flow is settled, so change only the words and the icon: "Open Upper A" with an arrow on Today; keep start and the play icon for the button that starts the clock. | `Workout/WorkoutTodayViews.swift:217`; `Workout/WorkoutRootView.swift:191`; `Routines/RoutineDayView.swift:359` | 4 | 1 |
| F11 | Program day (Workout-06) | Tapping a row opens the exercise, where sets are added; that is the page's main job. The row shows no sign of it. The one visible control is a pencil, and it edits the targets. | New users tap the pencil to log a set and land in a form about the plan. | Add the usual chevron as the row's sign. Move "Edit targets" to a swipe or the row's menu, or draw it in the quiet text colour. | `Routines/RoutineDayView.swift:281-298` | 4 | 1 |
| F12 | Exercise score (Library-08) | "3 × 97.5 kg" means three **reps** at 97.5 kg. On the program day "3 × 5–8" means three **sets**, and everywhere else the weight comes first. | It can be read as three sets of 97.5 kg: the wrong plan for the next level. | Write "97.5 kg × 3", as the same page's basis line already does. | `Scores/ExerciseScoreModel.swift:170`, `:179` | 4 | 1 |
| F13 | Today and Analysis, scrolled (Workout-02, Analysis-02, Analysis-03, Analysis-04) | Content is sliced under the pinned switch. In Workout-02 "Dumbbell Shoulder Press" is cut through its letters; Analysis has no fade at all, only a hard edge. | Half a word at the top of the screen reads as a broken layout. | One shared pinned header: opaque down to 8 pt under the switch, then a 16 pt fade, on both tabs. | `Workout/WorkoutStyle.swift:212`; `Analysis/AnalysisRootView.swift:84-89` | 4 | 2 |
| F14 | Coach, library, food search (Coach-01, Library-01, FoodLogging-03) | Placeholders measure 2.23, 2.43 and 2.45:1. They use the system placeholder colour. | "Search exercises" is the first thing to find in the library, and it is close to invisible under gym lights. | Pass an explicit prompt in `textSecondary`, as the summary's fields already do (`WorkoutSummaryView.swift:64`). | `Shared/FlatControls.swift:15`; `Coach/CoachChatView.swift:407`; `Nutrition/AddFoodView.swift:196` | 4 | 1 |
| F15 | Onboarding over the art (Onboarding-01, -09, -10, -11, -14) | Grey text on the blurred art measures 2.50 (limits), 2.81 (picked row's detail), 2.96 (name), 3.18 (goal) and 4.01 (frequency). | The first minute with the app, and the explanation of each question cannot be read. | Keep the art and the glass. Darken the shade (now 0.25 to 0.60 black) to at least 0.55 behind text, or set subtitles in `textPrimary`. | `Onboarding/OnboardingFlowView.swift:208-212`, `:256` | 4 | 1 |
| F16 | All muscles (Analysis-01, Analysis-04) | Amber bars and dots mean "weak", but the key above says amber is the level "Advanced" (same hex, `#E9B949`). The other bars are blue although the figure is coloured by level. | A weak muscle looks like an advanced one: the opposite of the truth. | Leave the level colours alone. Mark weak muscles with a word or a small down arrow in the neutral colour, and draw all bars in one colour. | `Analysis/MuscleOverviewView.swift:250-255`, `:84-86`, `:171-175` | 4 | 1 |
| F17 | History, workout detail, program editor, templates (Workout-10, -12, -04, -09) | List rows are system grey `#1C1C1E` without a hairline, next to `#1E2026` cards with one. Both are visible at once in Workout-10. | Pages one tap apart look like two apps. | Put `workoutListRow()` on every grouped section. | Helper `Workout/WorkoutStyle.swift:17`; missing in `History/HistoryView.swift:53`, `History/WorkoutDetailView.swift:199`, `Routines/RoutineEditorView.swift:122`, `:163`, `Templates/TemplateListView.swift:40-46` | 3 | 1 |
| F18 | Whole app (GuestInside-01 against GuestInside-05, LiveWorkout-04, Nutrition-07) | Two button shapes: 49 rounded rectangles, 23 capsules, and at least 5 made by hand. The same label has both shapes. | The main action has no fixed look to learn. | Choose the capsule, as `docs/DESIGN.md` already says for primary actions. Give the design system's buttons that shape and turn the workout buttons into thin wrappers, then delete the copies. | `Packages/DesignSystem/Sources/DesignSystem/Components/Buttons.swift:10`; `Workout/WorkoutStyle.swift:84-149`; `Workout/RestTimerView.swift:103-107` | 3 | 3 |
| F19 | Live and history (LiveWorkout-01, Library-11, Workout-12) | The same set reads `72.5 × 7`, `72.5 kg × 7 @ 2 RIR` or `125 kg × 4  RIR 2`. | Comparing today with last time means translating between formats. | One formatter for all: "72.5 kg × 7", then RIR in the secondary colour as "RIR 2". | `History/ExerciseHistoryModel.swift:92`; `History/WorkoutDetailView.swift:239-243`; `Workout/ActiveWorkoutModel.swift:217` | 3 | 2 |
| F20 | Live workout, navigation bar (LiveWorkout-01, RareStates-03) | The title and clock sit with their centre at about 113 of 390 pt, pushed left by the "more" button and Finish. In the empty workout they are centred, so the title moves when the first exercise is added. | The clock jumps and never sits where the eye expects it. | Move "more" into the leading group or into the title, so the bar is balanced, or left-align the title on purpose in every state. | `Workout/ActiveWorkoutView.swift:636-685` | 3 | 2 |
| F21 | Live workout, keypad (LiveWorkout-02, LiveWorkout-03) **[code]** for the stack | The rest bar and the keypad are both in the bottom inset, one above the other, which leaves about 330 pt for the log (not pictured). The keypad also repeats, in its own header, the value the lit cell already shows. | Correcting the next set while resting leaves about two rows in view. | While the keypad is open, shrink rest to a clock in the keypad's header, in place of the repeated value. | `Workout/ActiveWorkoutView.swift:37-43`; `Workout/WorkoutKeypadView.swift:52-60` | 3 | 2 |
| F22 | Live workout, RIR (LiveWorkout-01) | RIR is a menu, but it is 15 pt grey text without a box and looks exactly like the PREVIOUS column, which is not tappable. The KG and REPS boxes stand 4 pt apart. | Most users will never learn that RIR can be changed there. A sweaty thumb hits the wrong box. | Give RIR the same box as KG and REPS in the current row, and set the gap to 8 pt. | `Workout/ActiveWorkoutView.swift:273-280`, `:470-485` | 3 | 1 |
| F23 | First time with an exercise (Bodyweight-02) | The boxes read "0" and "0", and the bright ring invites a tap, but a set without reps cannot be completed (decision A16). | The most inviting control on the screen refuses to work. | Show an empty REPS box with a "–", dim the ring until reps exist, and let a tap on the ring open the reps keypad. | `Workout/ActiveWorkoutView.swift:394-431` | 3 | 2 |
| F24 | Exercise menu, live (LiveWorkout-06) | Nine items on see-through system glass over the live numbers. Details and warm-ups come first; Replace and Remove are near the end. The rest time in it measures 3.69:1. | In a full gym "Replace" is the item needed most, and it is found by reading the whole list. | Three groups: Replace, Note, History; then Rest, Warm-up, Superset; then Reorder, Remove. "Exercise details" can live on the name itself. | `Workout/ActiveWorkoutView.swift:211-254` | 3 | 1 |
| F25 | Summary (LiveWorkout-10) | The XP card stands between the figures and the records, so records, muscles and the comparison start below the fold. | After a workout the lifter wants to know what was lifted and what was beaten; XP comes third. | Order: figures, records, comparison, muscles, XP, feeling, notes. | `Workout/WorkoutSummaryView.swift:16-26` | 3 | 1 |
| F26 | Summary (Bodyweight-05, LiveWorkout-10) | "1 Exercises". The label is a fixed word, not a plural; "1 Sets" would appear the same way **[code]**. | The first page after the effort has a grammar mistake in a 36 pt figure. | Use plural entries in the String Catalog for sets, exercises and reps. | `Workout/WorkoutSummaryView.swift:86-87` | 3 | 1 |
| F27 | Program day (Workout-06) | "Exercises" and "Add Exercises" are inset about 36 pt; the title and the list card start at 16 pt. | The page has two left edges, so the header looks as if it belongs to something else. | Set the header's insets to 0 so it lines up with the title. | `Routines/RoutineDayView.swift:96-98`, `:166-181` | 3 | 1 |
| F28 | Program day (Workout-06) | The header takes about 400 pt: three figures in one narrow column with about 150 pt of empty space before the body map. Only about 2.5 exercises show above the start button. Today lays the same three figures out in a row. | The page is for the exercise list, and the list gets the smaller half. | Figures in a row under the title, as on Today; body map at about 120 pt beside or behind them. | `Routines/RoutineDayView.swift:141-164`; `Workout/WorkoutTodayViews.swift:154-160` | 3 | 2 |
| F29 | Program day (Workout-06) | The first letter of the day's name is cut: the "U" of "Upper A" loses its top left corner to the rounded corner of the list section. | It is the largest text on the page, and it looks damaged. | Move the header out of the inset section, or add 4 pt of leading space inside it. | `Routines/RoutineDayView.swift:74-80`, `:144-147` | 3 | 1 |
| F30 | Today (Workout-01) | Next to the date stand "12 wk" and a ring with "9". Nothing says that the first is a weekly streak that opens the week, and the second a rank. | Two unexplained numbers in the most valuable corner. | Keep both. Put the word under the number ("12 / week streak") or give "12 wk" the small calendar icon it already has at zero. | `Workout/WorkoutRootView.swift:119`, `:130-150` | 3 | 1 |
| F31 | Today (Workout-01) | "Or another day" is a 17 pt headline while the day names under it are 22 pt condensed: the heading is smaller than its rows. | The order of reading is upside down, and the other days compete with today's. | Rows in `headline`, heading in `title`. | `Workout/WorkoutTodayViews.swift:280`, `:305-306` | 3 | 1 |
| F32 | Today (Workout-01) | Exercise names are cut to one line: "Barbell Bench Press - Medium G…". "Next target" floats at the right above the first row. | The end of the name (grip, angle) is what tells two lifts apart. | Allow two lines, and put the caption in the row under the number, or drop it. | `Workout/WorkoutTodayViews.swift:167-172`, `:195-196` | 3 | 1 |
| F33 | History (Workout-10) | Today (the 22nd) is not marked in the calendar, and past rest days and days to come share one grey. The month arrows are bare images without a 44 pt frame. | "How long since I last trained?" is the calendar's one question, and it cannot be answered without knowing the date. | Ring today, dim the days to come to `textTertiary`, and give the arrows `HitTarget.minimum` frames. | `History/MonthCalendarView.swift:29-37`; `History/HistoryView.swift:81`, `:87` | 3 | 1 |
| F34 | Coach proposal (Coach-04) | Apply, Edit and Reject are three pills of equal width; the red one is as heavy as the others. | Accepting a new program should be clear, and refusing it should be quiet. | Apply filled at full width; Edit and Reject as text buttons under it. Use the shared button. | `Coach/ProposalCardView.swift:88-102` | 3 | 1 |
| F35 | History (Workout-10, Workout-11) | Rows are about 113 pt high, so about 2.3 show under the calendar, and months are not separated in the list. | Finding last month's leg day is a long scroll. | One line of exercise names instead of two, a month header between groups, and the date first. | `History/HistoryView.swift:53-62`, `:127-142` | 3 | 2 |
| F36 | Workout detail (Workout-12) | Sets are not numbered. Only warm-up rows carry a letter, which moves their text about 29 pt to the right of the rest. Each set uses a full-width 53 pt row that is half empty. | "What did I do on set 3?" means counting rows. | A fixed 28 pt first column with W, 1, 2, 3, as in the live log; rows of 44 pt. | `History/WorkoutDetailView.swift:226-251` | 3 | 1 |
| F37 | Exercise history (Bodyweight-08, Library-11) | Two capsule switches with white thumbs on one screen: the metric at the top, the range under the chart. Progress uses quiet text tabs for the same range. | Two equal switches; the main one has to be worked out. | Use `TextTabs` for the range here too. | `History/ExerciseHistoryView.swift:81-83`, `:234-237`; `Analysis/AnalysisStyle.swift:194` | 3 | 1 |
| F38 | Exercise history, one session (Bodyweight-08) | One dot in a 230 pt chart whose axis runs into days that have not happened (Dec 23, Dec 25), and "Dec 25" runs into the axis "0". The single dot is meant; the days to come are a side effect of the ±3 day padding. | An axis with days to come makes the app look wrong about today. | Pad only backwards and end at today. Halve the height until there are two points, with the text "Two sessions are needed for a chart." under it. | `History/ExerciseHistoryView.swift:147-232`; text `exercisehistory.chart.few` (in the catalog, used nowhere) | 3 | 1 |
| F39 | Exercise score (Library-07, Library-08) | "High confidence" is a full-width card with an icon, in the shape of a button, and it does not react when there are no reasons to show. "To the next level" is followed by "Next level: Elite". The basis gets a card for one line. | Tapping a card that does nothing teaches people to stop tapping. | Confidence as one line under the score, a button only when there are reasons. One heading for the next level. Basis as a footnote. | `Scores/ExerciseScoreView.swift:180-214`, `:226-235`, `:255-262` | 3 | 2 |
| F40 | Exercise detail (Library-04) | The navigation title says "Exercise". The real name is 22 pt, under a photo with grey bands of about 15 pt above and below it. Equipment and level tags look like the filter buttons of the library. | The name is the page's title and the third thing to be seen. | Fill the frame with the photo, put the name into the navigation bar when scrolled, and write the tags as one line of secondary text. | `Library/ExerciseDetailView.swift:114-130`; `Library/ExerciseImageCarousel.swift:22`, `:32` | 3 | 2 |
| F41 | Weekly summary (Workout-14, Workout-15) | One card about 520 pt tall holds "4/4 WORKOUTS" and a sentence, and there is one card per swipe. The value's size is a literal 64. | Several swipes for what fits on one screen. | Open on the list layout, or give each story card the week's bars or the body map to fill the space with meaning. | `Weekly/WeeklySummaryView.swift:78-87`, `:131-157` | 3 | 2 |
| F42 | Welcome (Welcome-01) | "Continue without an account" is white headline text with no border or chevron, and reads as a heading for the note under it. | People who want to try first do not see that they can. | `WorkoutQuietButton`, or the accent colour. | `Auth/GuestAccountViews.swift:12-20` | 3 | 1 |
| F43 | Recipe, template (Nutrition-07, Nutrition-08, Onboarding-19) | The bottom of "Add 1 serving to diary" and "Use this template" is darker than the top. Probably the tab bar's 16 pt fade is drawn over the pinned buttons **[code]**. | It looks like a gradient, or like a disabled button. | Draw the fade under pinned bars, or end it at the top of the tab bar on pages that have one. | `Sources/Shell/MainTabView.swift:209`; `Nutrition/Recipes/RecipeDetailView.swift:390-403`; `Templates/TemplateListView.swift:228-235` | 3 | 2 |
| F44 | Coach, after a suggestion (Coach-03) | Tapping a suggestion posts a 13-line prompt, which the user did not write, as the user's own bubble. | The answer is pushed off the screen, and it feels as if the app speaks for you. | Show only the suggestion's title in the bubble. | `Coach/CoachChatView.swift:207-211`; `Coach/CoachMessageRow.swift:31` | 3 | 2 |
| F45 | Onboarding progress (Onboarding-14, -15, -16) | The bar is full at "limits" and stays full for two more pages. | A full bar says "done", and then two consent pages follow. | Count the terms and contribution steps in the bar. | `Sources/Onboarding/OnboardingViewModel.swift:87-90` | 3 | 1 |
| F46 | Calories, no target (Nutrition-01) | "349 Eaten" stands beside a ring that says "349 kcal eaten". "Burned" shows a heart and no number because it is a hidden "connect Health" button. Without a target the bars are empty grey tracks. | The same number twice, a button that does not look like one, and bars that seem to say zero. | Without a target drop the left figure and the empty tracks (grams alone say it), and label the heart "Connect". | `Nutrition/NutritionSummaryCard.swift:32-39`, `:57-68` | 3 | 2 |
| F47 | Add food (Nutrition-03) | A selected "Search" tile directly over the search field does the same as the field. The "349" ring at the top has no unit or label. | One of the five largest targets is wasted, and the number has to be guessed. | Remove the Search tile and let camera, barcode and voice take the width. Add "kcal" to the ring. | `Nutrition/AddFoodView.swift:137`, `:150-159` | 3 | 1 |
| F48 | Settings (Profile-04, Profile-05, Profile-07) | Icon tiles in orange, blue, green, grey and red, with no rule behind the colours. Owned plates are a wall of filled blue pills, the look of the main button. | Colour stops meaning anything, and the plates look like a wall of main actions. | One neutral tile for all rows, red for delete only. Owned plates with an accent outline and a check, not a fill. | `Profile/ProfileStyle.swift:31-42`; `Profile/SettingsView.swift:525-556` | 3 | 1 |
| F49 | Coach (Coach-01 to Coach-04) | The navigation icons use the fill blue `#3A6BE0` on black (4.36:1); every other tab uses the lighter accent. Font sizes 14, 15, 17, 18 and 20 are literals and do not grow with the text size. | Dimmer icons than anywhere else, and a chat that ignores the reader's text size. | `DSColor.accent` for icons, `DSFont` for text. | `Coach/CoachChatView.swift:112`, `:123`, `:361`, `:366`, `:439` | 2 | 1 |
| F50 | Live, program day, exercise history (Workout-06, LiveWorkout-01, Library-11) | "Add set" and "Add Set", "Add exercise" and "Add Exercises"; empty values are "—", "–" and "--". "Leave superset" and "edit targets" each have two different icons **[code]**. | Small doubts about whether two things are the same. | Sentence case for all, "—" for no value, one icon per action. | `Localizable.xcstrings` (`exprogress.addSet`, `routine.day.addExercises`); `Analysis/BodyOverviewSection.swift:85`; `Workout/ActiveWorkoutView.swift:234`, `:478`; `Routines/RoutineDayView.swift:284`, `:324`, `:327` | 2 | 1 |
| F51 | Bar above the tabs (LiveWorkout-08) | The exercise name is cut: "Bent Over Barbell…". | It is the only thing the bar has to say. | Allow a second line for the name, or let it shrink to 80% before it is cut. | `Workout/MiniWorkoutBar.swift:16-18` | 2 | 1 |
| F52 | Workout and Calories headers (Workout-01, Nutrition-01) | The switch starts at about y 133 on Workout and about y 128 on Calories. The date reads "Tue, Dec 22" on one and "Tuesday, December 22" on the other. | The header twitches with each change of tab. | One header with one height; the short date on both. | `Workout/WorkoutStyle.swift:24-45`; `Workout/WorkoutRootView.swift:113-128` | 2 | 1 |
| F53 | Workout detail (Workout-12) | The five rating stars are disabled while reading, but look just like the ones that can be tapped. They are also about 20 pt, with 4 pt between them. | A dead control in the middle of the page. | Reading: only the filled stars, as text ("4 / 5"). Editing: 44 pt targets. | `History/WorkoutDetailView.swift:180-195` | 2 | 1 |
| F54 | Diary (Nutrition-01) | The hairline between Dinner and Snack is missing in the picture although the code draws one before every row (cause unknown). Meal rows start 8 pt from the card's edge, the summary above them 16 pt. "Breakfast →" uses an inline arrow where the rest of the app has a chevron. | The card's rows do not line up with its own header. | Padding 16, a chevron at the end, and check the hairline on a device. | `Nutrition/NutritionMealsCard.swift:22-29`, `:38-42`, `:61` | 2 | 1 |
| F55 | Recipe (Nutrition-07) | The overline holds a flag emoji. The four facts sit 1 to 2 pt off each other because their icons differ in height, and the four orange icons only decorate. Calories appear twice on the page. | The one emoji in an app of line icons, and a table that does not sit straight. | Country in words, facts without icons, calories once. | `Nutrition/Recipes/RecipeDetailView.swift:152-175`; flag line not located | 2 | 1 |
| F56 | Exercise history, opening (Library-10) **[guess]** | The picture is almost black: only a back button and the coach icon. Probably caught in the middle of the push. In the code the title stays empty until the model has loaded. | On an old phone this could be a visible blank page. | Pass the exercise's name with the route, so the title is there from the first frame. | `History/ExerciseHistoryView.swift:21-33` | 2 | 2 |

## Seen, but not design work

Listed so nobody files them as new; the cause was not looked into.

- **"Score over time" is empty** with 48 workouts logged (Analysis-06). The view only needs two points
  (`Analysis/Progress/ProgressChartsView.swift:246`), so the cause is in the data.
- **The strip's week starts on Sunday, the weekly summary's on Monday** (Workout-01, Workout-14). The strip follows the
  phone's region (`Workout/WorkoutWeek.swift:49`), the summary always uses Monday
  (`Packages/DataKit/Sources/DataKit/Scoring/WeeklySummary.swift:15`). Only visible in regions that start on Sunday.
- **"Up next" shows a day of a program whose "Active program" switch is off** (Workout-01, Workout-04). Decision
  A13 may explain it **[guess]**; the words on the two pages contradict each other either way.
- **"Coach comments" is on while "AI data sharing" is off** (Profile-08, `Coach/CoachSettingsSection.swift:21-38`).

## The 10 changes with the best effect per effort

1. **Make the current set unmistakable** (F01, F22): a full-width band, an accent number, and boxes only on that row.
2. **Pin "Finish workout" when all sets are done, and "Done" on the summary** (F02, F09): the same filled button in the
   same place.
3. **Tighten the live log** (F03, F04): no row insets, 24 pt between exercises, a one-line suggestion, column heads in the
   pinned header.
4. **Say what comes next during rest** (F07): one line in the rest bar.
5. **One way to write a set** (F12, F19): start with "97.5 kg × 3" on the score page; it is one line.
6. **Honest words on the way into a workout** (F10, F11): "Open Upper A" on Today, a chevron on the program day's rows.
7. **Calm the summary** (F08, F25, F26): no amber for less volume, records before XP, correct plurals.
8. **Fix the dim text** (F14, F15, F06): explicit placeholder colour, a darker shade in onboarding, an opaque finish sheet.
9. **`workoutListRow()` on every grouped list** (F17, F27): a few lines each, and the two greys are gone.
10. **Free the amber** (F16): mark weak muscles with a word, so amber means "Advanced" again.

# Backlog (autopilot)

Order: data loss, logging speed, onboarding, retention, visual polish, monetisation, listing. Impact and effort are 1 to 5.
An item is done when its criteria hold, tests exist, it was seen in the simulator and its diff was reviewed.

| # | Item | Impact | Effort | State |
|---|---|---|---|---|
| 1 | Own rows survive another account's leftovers (B1, B2) | 5 | 1 | done |
| 2 | Honest screen when the store does not open (B4) | 5 | 2 | done |
| 3 | Open on the stored session (B3) | 5 | 2 | done |
| 4 | Find the exercise you mean (B9) | 5 | 2 | done |
| 5 | One flow per set: keypad finishes the set, supersets alternate (B5, B7) | 5 | 3 | done |
| 6 | Undo in the live workout (B6) | 4 | 2 | done |
| 7 | Correct plateau insight (B10) | 4 | 2 | done |
| 8 | Start without an account (U1) | 5 | 4 | done |
| 9 | Bring your history: Strong and Hevy import (U3) | 5 | 4 | done |
| 10 | No second questionnaire at first launch (U2) | 4 | 1 | done |
| 11 | Subscription row in Settings (B11) | 2 | 1 | built, not seen in the simulator |
| 11b | Levels in kilograms instead of the broken distribution chart (U9) | 3 | 2 | built and tested, not seen in the simulator |
| 12 | Minimised workout shows the rest (U4) | 3 | 1 | done |
| 13 | Export as CSV other apps read (U3) | 3 | 2 | done |
| 14 | One surface for pushed pages and sheets (U6) | 3 | 2 | partly: search, sheets; back buttons are the system's |
| 15 | Light appearance, text sizes, SE and Pro Max round (U7) | 4 | 3 | next |
| 16 | Numbers in the user's format (U5) | 2 | 1 | done |
| 17 | Rating prompt after a good workout | 3 | 1 | built and tested, not seen |
| 18 | App Store listing draft, privacy policy brought up to date | 4 | 2 | drafts written, need the owner |

## Acceptance criteria

**4.** "bench", "squat", "deadlift", "row", "curl" and their Turkish words list the common barbell lift first. An exercise
the user has trained outranks one they have not. "Recently used" comes from the workout history of the signed-in user.

**5.** With the keypad open, the last key on reps completes the set, starts the rest and closes the keypad when the set
was the last one. In a superset the next set is the partner's, and the rest starts after the round. A pre-filled set still
takes one tap.

**6.** Removing a set or an exercise offers "Undo" for a few seconds and brings back the same values, completion and
position. No confirmation dialog is added.

**7.** A lifter whose heavy and light days both rise is not told they stalled. The text names the period the test looks at.

**8.** From the sign-up methods a person can go on without an account; everything that needs no server works; signing up
later keeps every row; signing in to an existing account asks before mixing.

**9.** A Strong or Hevy CSV is read on the device, exercises are matched to the catalogue, unmatched ones can be mapped or
kept as custom exercises, a preview shows what will be added, the import can be undone, nothing is imported twice, and
records, scores and score history are rebuilt.

**10.** The first screen after sign-up is the app. The food questions open from "Set daily target".

**11.** Settings has a subscription row that opens the same page as the Profile row.

**12.** While resting, the bar shows the countdown and the next set.

## Pick up here (stopped 2026-12-22 04:10, usage limit)

1. Run `tools/autopilot/test.sh ui`. The last run was stopped after 14 tests with five failures: three in `CoachUITests` (the consent
   buttons were hidden behind the container's identifier; `screenIdentifier` should fix it, not rerun yet) and two in
   `AccessibilityAuditUITests` ("Contrast failed" on a tab, "Hit area is too small" in the live workout). The audit now prints
   the element (`AUDIT ...` lines in `ui.log`). There is no UI baseline from before this run, so whether they are old is unknown.
2. Picture the level list, the subscription row and the import on iPhone 14: `tools/autopilot/tour.sh OUT testLibrary testProfile`.
3. Item 15: light appearance, accessibility text sizes, iPhone SE, iPhone 18 Pro Max, Turkish.
4. Second independent review (items 8 to 18), then a fresh audit.

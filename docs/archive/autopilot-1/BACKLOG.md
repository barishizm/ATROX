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
| 11 | Subscription row in Settings (B11) | 2 | 1 | done |
| 11b | Levels in kilograms instead of the broken distribution chart (U9) | 3 | 2 | done |
| 12 | Minimised workout shows the rest (U4) | 3 | 1 | done |
| 13 | Export as CSV other apps read (U3) | 3 | 2 | done |
| 14 | One surface for pushed pages and sheets (U6) | 3 | 2 | done except the back button: its glass cannot be switched off without replacing the button and losing the swipe back |
| 15 | Light appearance, text sizes, SE and Pro Max round (U7) | 4 | 3 | done; Pro Max running |
| 16 | Numbers in the user's format (U5) | 2 | 1 | done |
| 17 | Rating prompt after a good workout | 3 | 1 | built and tested, not seen |
| 19 | Lock Screen: next set with its weight, "Set done" without unlocking | 5 | 2 | done |
| 20 | Second review: guest hand-over, import scale and time zones, score history, export | 5 | 3 | done |
| 21 | Say when a weight counts one side or one hand | 4 | 1 | done |
| 22 | Coach proposals name the exercises | 4 | 1 | done |
| 23 | Rest time per exercise | 4 | 2 | done |
| 24 | Offer the program that fits after the first questions | 5 | 1 | done |
| 25 | The next day without a weekly plan, on the tab, widgets and shortcuts | 4 | 2 | done |
| 26 | Rest alert when the app is not on screen | 5 | 1 | done |
| 27 | Move exercises and make supersets during the workout | 4 | 2 | done |
| 28 | Packaged food search works and says when it does not (B25) | 5 | 1 | done |
| 29 | Log again what was eaten before | 4 | 1 | done |
| 30 | Paywall closes, returns to the feature, no filler (U13, U15) | 4 | 1 | done |
| 31 | Reduce Motion everywhere, enforced (B27) | 3 | 1 | done |
| 32 | Lock Screen after the app was killed (B26) | 4 | 1 | done |
| 33 | Repetitions as the measure of bodyweight work (B29), names however split (U19) | 4 | 2 | done |
| 34 | Tabs open in one piece (U17) | 4 | 1 | done |
| 35 | The restore page does not lock the app (B28) | 5 | 1 | done |
| 36 | Failed deletions are said, typed forms stay (B30, U18) | 3 | 1 | done |
| 37 | From "Finish" to the summary without an empty workout (B33) | 4 | 1 | done |
| 38 | Fourth review (B31, B32) | 5 | 2 | done |
| 39 | Diary follows the day, honest water unit, deletions and confirmations (B34) | 4 | 2 | done |
| 40 | Every online part says when it cannot load (B35) | 4 | 2 | done; not tried on a real weak connection |
| 41 | VoiceOver labels, values, coach announcements (B36) | 4 | 2 | done; not listened to by hand |
| 42 | Calories audit: barcode, target, numbers, camera (B37) | 4 | 2 | done |
| 43 | Workout, history and profile audit: twelve findings (B38) | 5 | 3 | done |
| 44 | Texts follow the in-app language (B39) | 4 | 1 | done |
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

## Pick up here

The owner ended the run on 22 December, before the 24 hours were over. Left open:

1. A recording in light appearance and on iPhone SE (`record.sh`).
2. VoiceOver order by hand; every tab without a network, on a device.
3. Pushed pages show a black page while they load; measure a Release build before changing anything.
4. Not audited: week and streak across a clock change, Apple Health import, sync conflicts, a deleted custom exercise in old
   workouts, App Intents, the String Catalog key by key.
5. No independent review has read items 39 to 44.

# Autopilot progress

**Run start (do not change):** `Tue Dec 22 02:20:11 EET 2026` (epoch 1797898811)
**Earliest finish:** 24 hours later, epoch 1797985211
**Branch:** `autopilot`, cut from `a200ee7` (app-wide redesign, PR #133)

After a context compaction: re-read docs/AUTOPILOT.md, this file and docs/BACKLOG.md.

## Cycle log

| Start | End | Work | Result |
|---|---|---|---|
| 02:20 | 03:10 | Phase 0 to 2: baseline, first fixes, screen tour, audit, research, backlog | 4 fixes, 58 screens pictured |
| 03:10 | 04:00 | Items 4 to 13 and 16: search, set flow, undo, plateau, guest mode, import/export, polish; independent review with ten findings, nine fixed | app 530, DataKit 590 tests |
| 04:00 | 04:10 | Level list, rating rule, subscription row, listing and privacy drafts. Stopped by the usage limit; see "Pick up here" in BACKLOG.md | app 532 tests pass, UI tests open |
| 08:16 | 08:45 | (Nothing ran between 04:10 and 08:16.) UI tests to green, Lock Screen set completion, second independent review: 13 bugs, all fixed; listing corrected | app 539, DataKit 600, UI suites that failed pass |
| 08:45 | 10:05 | Light appearance, iPhone SE in Turkish, accessibility text size XL, toolbar glass, percent and duration formats, coach proposals, rest per exercise | app 541, DataKit 601 |
| 10:05 | 10:45 | Onboarding seen end to end, suggested program, next day in the rotation, widgets, rest alert in the background, order and supersets live. First full green UI run | app 542, DataKit 607, UI 28 |
| 10:45 | 11:15 | Third independent review and its fixes, guest button on the real sign-up page, Lock Screen after a kill, 14 animation repositories looked at | app 545, DataKit 611 |
| 12:16 | 13:00 | (Nothing ran between 11:15 and 12:16.) Appllama skill as a checklist: packaged food search repaired, foods logged before, paywall, Reduce Motion, labels; Lock Screen refresh | app 546, DataKit 617, UI: 3 new |
| 13:00 | 13:55 | Swallowed errors listed, bodyweight history, search, recordings scanned frame by frame: wrong content on opening three tabs, restore page | app 549, DataKit 619, UI 34 at 13:09 |
| 13:55 | 14:35 | Fourth independent review: 15 findings, all but one fixed (the Search tile stays, it is a decision); finish to summary | app 551, DataKit 621, UI 34 at 14:03 |
| 14:35 | 14:55 | Items 39 to 43: diary, offline parts, VoiceOver, Calories audit, workout and history audit (three agents reading code) | coded, first build failed on a test |
| 17:11 | 18:00 | (Nothing ran between 14:55 and 17:11.) Tests for the above, texts in the in-app language (44), full UI suite. **The owner ended the run here, before 24 hours** | app 566, DataKit 622, UI 37 |

## Test gate

- Per item: `tools/autopilot/test.sh pkg <touched packages>`, `test.sh build`, `test.sh unit`, `test.sh lint`.
- Every five items and at the end: also `test.sh ui`.
- Pictures: `tools/autopilot/tour.sh OUT [testLiveWorkout ...]` (`LANG_CODE`, `THEME`, `TEXT`, `UDID`), sheets with
  `tools/autopilot/sheet.py`. The tour uses an in-memory account; it never touches the installed app's data.
- Motion: `tools/autopilot/record.sh OUT testAnalysis …` records and lists flashes, blinks and jumps.
- Simulators: iPhone 14 `6167C52B-1138-4104-B243-51175030CB77` (default, holds the user's debug account), iPhone SE 2
  `8908FB29-442A-43EA-9A5F-F4447EC3B102`, iPhone 18 Pro Max `CB9E4CFD-CF99-44C1-AB4C-8774107AEF1B`. One booted at a time.
- The user's debug store was restored after an accidental wipe; a copy is in `~/Downloads/ATROX-simulator-backup-2026-12-22`.
- The keep-awake hold lasts 12 hours: renewed 12:16, ask again around 23:30.
- A crash inside SwiftUI right after changing the return type of a shared `View` helper is a stale incremental build: delete
  `DerivedData/ATROX-…/Build/Intermediates.noindex/ATROX.build` and build again before looking for a bug.

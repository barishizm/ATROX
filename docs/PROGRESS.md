# Autopilot progress: UI and motion

**Run start (do not change):** `Tue Dec 22 18:05:52 EET 2026` (epoch 1797955552)
**Earliest finish:** 100 hours later, `Sat Dec 26 22:05:52 EET 2026` (epoch 1798315552)
**Branch:** `autopilot`, from `e32980b` plus a local merge of `origin/main` (no content change). Never pushed.

After a context compaction: re-read docs/AUTOPILOT.md, this file, docs/DESIGN.md and docs/BACKLOG.md.
The first autopilot run (22 December, 02:20 to 18:00) is in `docs/archive/autopilot-1/`.

## Time check

```bash
echo $(( ($(date +%s) - 1797955552) / 3600 )) hours
```

## Cycle log

| Start | End | Work | Result |
|---|---|---|---|
| 22 Dec 18:05 | 19:45 | Setup, "before" pictures, live workout polish (items 1–6) | The owner saw no change and asked for a new look |
| 22 Dec 19:45 | 20:57 | New look (B11): Today, Programs, program day, summary, calories, coach, profile, analysis, templates, editor, history, weekly, paywall, live workout | Lint and package tests pass; unit 569 of 570 (`refundRevokesAccess`, a known simulator state) |
| 22 Dec 20:57 | 22:04 | Onboarding, Create, sign-in and intro, library, exercise page, exercise score, past workout | Full UI suite: 1 audit failure, fixed; auth, audit, live workout, onboarding and nutrition suites pass; lint passes |
| 22 Dec 22:04 | 23 Dec 00:01 | Independent review worked through: program editor, live workout cards, muscle page, history chart, filter sheet, water, sign-in, coach proposals, onboarding layout, forms; ten new photographs with focus points | Full UI suite 31 of 31 before the photographs, unit 570 of 570 and lint after them |

## Test gate

- Per item: `tools/autopilot/test.sh build`, `test.sh unit [Suite]`, `test.sh pkg <touched packages>`, `test.sh lint`.
- Every five items and at the end of a round: also `test.sh ui`.
- Pictures: `tools/autopilot/tour.sh OUT [testLiveWorkout ...]` (`LANG_CODE`, `THEME`, `TEXT`, `UDID`), sheets with
  `tools/autopilot/sheet.py`. The tour asks for an in-memory account, but iOS can start the app without the test arguments (B5).
- Motion: `tools/autopilot/record.sh OUT testAnalysis …` records and lists flashes, blinks and jumps.
- Simulators: **"ATROX Autopilot iPhone 14" `786A5733-FABB-469D-B69E-B554BD5C894B`** (default, nobody signed in), iPhone SE 2
  `8908FB29-442A-43EA-9A5F-F4447EC3B102`, iPhone 18 Pro Max `CB9E4CFD-CF99-44C1-AB4C-8774107AEF1B`. One booted at a time.
  **Never run tests or tours on the user's iPhone 14 (`6167C52B…`)**: see DECISIONS B5; `device.sh` refuses it.
- The simulator needs commands outside the sandbox (CoreSimulator is blocked inside it).
- A crash inside SwiftUI right after changing the return type of a shared `View` helper is a stale incremental build: delete
  `DerivedData/ATROX-…/Build/Intermediates.noindex/ATROX.build` and build again before looking for a bug.
- Keep-awake hold lasts 12 hours: taken 22 Dec 18:07, ask again (`request_keep_awake`, session_idle) about every 11 hours.
- "Before" pictures: contact sheets in `docs/screenshots/autopilot-2/before/`, full size and videos in
  `~/Downloads/ATROX-autopilot-2/before/`. `ios/build/` is ignored by git and may be wiped.
- Reference skills (user's suggestion, 22 Dec): twostraws/SwiftUI-Agent-Skill, AvdLee/SwiftUI-Agent-Skill (MIT); what matters
  from them is distilled into docs/DESIGN.md.
- **Stopped by the user on 23 Dec 00:02** (goal cleared). Pushed, pull request to `main`, build 20 for TestFlight. Next, if resumed: motion on video.

# Autopilot decisions

Decisions made during the autopilot run (started 2026-12-22 02:20). Product decisions the user already settled live in
`00-KARARLAR.md`; those win. Anything that would contradict them goes to `BLOCKED.md` instead of being changed.

| # | Decision | Reason |
|---|---|---|
| A1 | Work in the existing worktree on a new `autopilot` branch cut from `a200ee7` (the open redesign, PR #133). | AUTOPILOT.md asks for the branch; the redesign is the newest state of the app and is not merged yet. |
| A2 | Run tests locally, although the standing rule is "tests run on CI". | AUTOPILOT.md says "build and run all tests" and "never push", so CI cannot be the gate for this run. |
| A3 | One simulator booted at a time: iPhone 14 by default, iPhone SE and iPhone 18 Pro Max only for size checks. | Standing rule of the project plus 8 GB of memory. |
| A4 | Hosted Supabase projects are never written to. Server changes are written and tested locally, then listed in `BLOCKED.md`. | "Build and test it locally only", "never deploy". |
| A5 | The brief is treated as verify, fix and polish, not rebuild. | Design system, backend, StoreKit 2, TR/EN, privacy manifest and legal drafts already exist (see REPORT.md). |
| A6 | The simulator's app data is copied before every test run (`tools/autopilot/test.sh`). | A test run triggered a wipe of the debug account on the first cycle (AUDIT B1). |
| A7 | Settled by the user, not to be changed in this run: tab order and launch tab (Calories), the icon-only tab bar, Start → day page (`Set Ekle` flow), Calories colours (16a), the purple e1RM chart (16c), the anatomy figure and level colours, Analysis card ground and `TextTabs`, the coach's handwritten greeting, the mascot and XP, no recovery/fatigue estimate. | `docs/superpowers/specs/2026-12-22-app-redesign-design.md`, "Dokunulmayanlar". |

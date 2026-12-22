# App audit (autopilot, 2026-12-22)

Severity: **P0** data loss or crash, **P1** hurts the core workout loop, **P2** visible flaw, **P3** debt.
Status: open, fixed (commit), blocked, rejected (with reason).

## Baseline (commit a200ee7)

- Build for testing: succeeded, 56 s from a warm cache.
- Tests: app unit 512, StrengthKit 91, DesignSystem 42, CoachKit 85, DataKit (see PROGRESS.md), all passing.

## Bugs

| # | Sev | Finding | Evidence | Status |
|---|---|---|---|---|
| B1 | P0 | Signing in while the store holds **one** row of another user deletes **every** row on the device, including the signed-in user's own unsynced workouts. | `SyncCoordinator.activate` calls `wipeAll()` when `hasRows(notOwnedBy:)` is true. Reproduced for real: 50 workouts and 574 sets were deleted at 02:23:29 because of a single foreign profile row. Recovered from the SQLite log. | open |
| B2 | P0 | A unit test writes a profile row into the installed app's real app-group store and only soft-deletes it, which arms B1 on the developer's device. | `LocalStoreTests.appGroupContainerOpensAndPersists` | open |
| B3 | P1 | Opening the app with an expired session waits for the network before showing anything ("Loading…"). On weak gym signal that can last as long as the request timeout. | `SupabaseAuthService.restoreSession` awaits `client.auth.session`, which refreshes an expired token first. | open, to measure |
| B4 | P0 | If the app-group store cannot be opened (failed migration, disk full) the app silently opens a second, empty store in its sandbox. The user sees an empty account and logs into a store that is abandoned later. | `AppContainer.makeStore` | open |
| B5 | P1 | Supersets are not followed: after a set the "next" set and the keypad go to the next set of the same exercise, and the rest timer starts after every set of the pair. | `ActiveWorkoutModel.nextOpenSet`, `startRestAfter` | open |
| B6 | P1 | Removing an exercise from a running workout deletes its completed sets at once, with no confirmation and no undo. A full swipe on a set does the same. | `ActiveWorkoutView` header menu, `swipeActions` | open |
| B7 | P1 | The keypad's last step does not complete the set: after typing the reps the user must close it or find the small circle. | `ActiveWorkoutModel.advance` | open |
| B8 | P2 | UI tests write favourites and recents of the fake account into the real app's `UserDefaults`. | ILERLEME 2026-12-22 note (3) | open |

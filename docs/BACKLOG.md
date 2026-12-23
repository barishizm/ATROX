# Backlog: UI and motion

## After the release mission (23 December 2026)

- [ ] Goals and confirmed sets on every device of an account: they live in `UserDefaults`; syncing needs a table with RLS and a
  local schema version.
- [ ] Settings pages mix the grey system headers with the app's cards.
- [ ] iPhone Duo on a real device or its simulator: hinge, folding during a workout, keyboard on the closed screen.
- [ ] Tinted and clear home screen for the widgets.

From the visual audit of 22 December (F numbers; read it with `git show 18dc082:docs/AUDIT.md`), the first recordings
(M numbers) and own findings. Worst first; the live workout leads. A box is ticked when the change is built, tested, looked at in the picture matrix, reviewed and
committed. When the list is empty: new audit, new round.

## Taps to log a set (must not grow)

Counted on `a1936b1`, before this run.

| What | Taps before | Way |
|---|---|---|
| Set as planned | **1** | ring |
| Other weight, planned reps | **digits + 3** | weight box, digits, →, ✓ |
| Other weight, straight to done | **digits + 2** | weight box, digits, ring of the row |
| Other reps | **digits + 2** | reps box, digits, ✓ |
| One plate step more | **4** | weight box, +, →, ✓ (or **3** with the ring) |
| Same as last time | **4** | weight box, Same, →, ✓ |
| Take a set back | **1** | ring |
| Next set while resting | **1** | ring (the rest starts again by itself) |
| Finish, all sets done | **2** | Finish, Finish |

## Round 2: the "night gym" look (from 22 December, evening)

Asked for by the user: visibly beautiful first, everything else in the background. Replaces the order of round 1, whose
open points are folded in where a page is rebuilt.

- [x] Main tabs, program pages, history, weekly summary, Pro
- [x] Onboarding, Create, exercise page, library, score, signed-out pages, past workout, forms
- [x] White clock and battery over photographs in the light appearance
- [x] iPhone SE and Pro Max looked at for the rebuilt pages
- [ ] Finishing a workout: the log goes out of sight before the open sets are dropped (built, still to be recorded)
- [x] Muscle rows open their page; the muscle page itself in the new look (never photographed before)
- [ ] Findings of the independent review of 22 December
- [ ] Movements on a recording made on a quiet machine (the recordings of 22:45 and 22:52 ran at a load of 60 to 100)
- [ ] Large text on the rebuilt pages
- [x] Exercises without a picture: looked at, nothing to do. All 142 scored exercises ship with theirs, 3 of 876 have none;
  the icon in the tours is a download the test simulator does not make

## Round 1

### Live workout

- [ ] **1. Motion and haptics foundation; keypad and bars dock** (M1 to M5). `DSMotion`, haptics by meaning, keypad rises and
  leaves as one piece, list makes room in the same movement. *Done when:* no frame shows a key apart from its panel, or black
  under it; success is felt only for a set that got done.
- [ ] **2. The set to do now is unmistakable** (F01, F22, F23, F03, F04). Band across the width, accent number, the only filled
  boxes; planned numbers grey, lifted numbers white; one-line hint; column heads pinned with the name; two exercises visible.
  *Done when:* a stranger names the next set in a picture within a second; two complete exercises fit on an iPhone 14.
- [ ] **3. Rest says what is next** (F07, F21). "Next: Bent Over Barbell Row, 62.5 kg × 6"; quiet −15 / +15; with the keypad open
  the rest is a clock in its header. *Done when:* the next set can be read without looking at the list.
- [ ] **4. Finishing** (F02, F06, F09, F20). Filled "Finish workout" when every set is done, a flat sheet instead of the bubble,
  a balanced bar with the progress of the workout, "Done" at the bottom of the summary.
- [ ] **5. Supersets read as one thing** (F05). Blue bar and letter as on the program day, no gap between partners.
- [ ] **6. Exercise menu in the order of need** (F24).
- [ ] **7. Summary** (F08, F25, F26). Calm comparison, records before XP, plurals; the figures count up once.
- [ ] **8. Bar above the tabs** (F51), and its way into the workout and back.

### Way in

- [ ] **9. Today** (F10, F30, F31, F32, F52).
- [ ] **10. Program day** (F11, F27, F28, F29).
- [ ] **11. Pinned headers do not slice content** (F13), tab bar fade does not darken buttons (F43).

### One system

- [ ] **12. One button** (F18): capsule everywhere, one component.
- [ ] **13. One list row** (F17) and one section header.
- [ ] **14. One way to write a set** (F12, F19, F50).
- [ ] **15. Text you can read in a gym** (F14, F15, F49).
- [ ] **16. Named hero sizes, no literal sizes** (S5).

### Looking back

- [ ] **17. History list and calendar** (F33, F35).
- [ ] **18. Workout detail** (F36, F53).
- [ ] **19. Exercise history** (F37, F38, F56).
- [ ] **20. Weekly summary** (F41).

### Analysis and score

- [ ] **21. Muscles** (F16).
- [ ] **22. Exercise score** (F39, F12).
- [ ] **23. Charts drawn once, selection answers** (DESIGN, Charts).

### The rest

- [ ] **24. Exercise page and library** (F40).
- [ ] **25. Coach** (F34, F44).
- [ ] **26. Calories, add food, recipes** (F46, F47, F54, F55; 16a colours stay).
- [ ] **27. Welcome and onboarding** (F42, F45).
- [ ] **28. Settings and profile** (F48).
- [ ] **29. Empty, loading and error states, everywhere.**
- [ ] **30. Large text, light appearance, iPhone SE and Pro Max, Reduce Motion: one full pass.**
- [ ] **31. Scrolling and typing performance** (redraws while the clocks tick, long history).

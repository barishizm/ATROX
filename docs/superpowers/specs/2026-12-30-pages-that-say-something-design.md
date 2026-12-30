# Pages that say something: closing the empty places in the app

30 December 2026. Asked for by the owner: "go through the app from start to finish … as symmetric, simple, useful and well
made as Apple's own apps. No AI slop. It looks very empty and insufficient, as if something were missing or wrong." The owner
handed over the decisions; the plan and the choices below are the designer's, inside `00-KARARLAR.md` 16 to 16r.

## What was wrong

Looked at on the owner's account (52 workouts, no weekday plan, no calorie target), on the demo account and on a new one.

1. **Hollow containers.** Week pills without a mark, "0 / 30" over an empty bar, tiles that hold a dash, one-word cards.
2. **Half-filled rows.** Chips and range tabs that stop at a half or three quarters of the width, a score with nothing beside it.
3. **Numbers alone.** No goal, no change, no small picture, although the models already load them: `DashboardFacts` carries the
   week's goal, the last record, the most improved lift and the 30-day change of the score, and no page showed any of it.
4. **Holes.** Double gaps from views that are there but empty, a black band under the Analysis switch, a black first second.

## Rules for this pass

Taken from how Apple's Health (redesigned, December 2026) and Fitness build a page: picture, verdict, pairs of figures, lists.

- **Nothing hollow.** A value that does not exist is not drawn. If one action creates it, that action stands in its place.
- **A number has company**: its goal, its change, or a small picture of the last weeks. Only from what a model already offers;
  scores are worked out in `StrengthKit` alone. Small pictures are plain shapes (`MiniBars`, `MiniLine`), not a `Chart` each.
- **Rows fill the width in equal parts.** Two tiles, two halves, one full line. Neighbours have the same height.
- **One section title**: the title, and on the right at most a plain-text link ("All ›") or one round button.
- **Colour stays information** (16k): brass for earned, level colours for levels, water blue for water. No new hue.
- **The first paint does not wait and does not jump.** What is new and slow loads after `whenShown` into a place that is already
  as tall as it will be.

## Order and checklist

Built in this order. Every page was looked at on the demo account in dark and Turkish and in light and English; the tabs also on
a new account, on a small (375 × 667) and a large (440 × 956) window and on the open iPhone Duo (951 × 669).

- [x] **Workout, Today.** Pills lose their empty third when no day has a mark; trained days are brass. Below the day: "Summary"
      as two rows of two tiles (workouts against the goal, sets with eight weeks of bars, last record, most improved).
      Cardio in one row with the seven days. The double gap is gone. The block at the top (16o) stays as it is. On a wide window
      the summary fills the column under the dial.
- [x] **Workout, new account.** The suggested program is a photograph; the two other ways stand side by side.
- [x] **Analysis, Muscles.** No band under the switch. The score with its line and its change. The two lenses share the width.
      The level key becomes one bar of the muscles by level with their counts. Strongest and weakest as a pair. Body: no dashes,
      the weight with its line, the links in one list. Recovery: instead of "Every muscle" in an empty card, each ready muscle
      with the day it last worked, the longest wait first.
- [x] **Analysis, Progress.** Ranges across the whole width, an empty state that shows what will be here.
- [x] **Analysis, Insights.** The finding, a small picture of its numbers, the whole card opens it.
- [x] **Coach.** Logo, greeting and the three outlined starters stay. (One card with a question about the own week was built and taken
      back at the owner's wish.) The greeting has its name from the first moment.
- [x] **Profile.** No black page; sync and social trouble in one card.
- [x] **Exercise page.** The estimated max as a line, instead of two grey buttons.
- [x] **Calories, Fasting.** The day as a dial with the hours of the plan, the last fasts as bars, the usual plan picked already;
      the health warning is readable before the first fast. An ended fast under one hour is not counted: it was begun by mistake.
- [x] **Calories, the meal page.** It was a list of one row on black. Now the photograph, the total against its share of the day,
      the macros, what was eaten, and what was logged before, one tap each. A meal without food offers the last one.
- [x] **Recipes.** The card is the photograph, as the meals of the diary are.
- [x] **Weekly summary, History, Cardio, score and muscle pages.** One-line cards joined, voids closed. The week is a page of
      figures; its story cards moved behind a button in the bar.

## Approaches

| | What | Trade-off |
|---|---|---|
| **A (picked)** | Page by page, from the owner's state; a shared piece moves to `DesignSystem` when a second page needs it | Every step is visible; two pages may differ for a while |
| B | Unify the design system first | Invisible for days, and the complaint is about what is on the pages |
| C | A new look | Contradicts 16k to 16r, settled in the last week by the owner |

## Not built, offered to the owner

Two-line "live" switches as in Health (would reshape 16h and 16l), a hue per category (against 16k), a title over Analysis
(the page was built without one on purpose).

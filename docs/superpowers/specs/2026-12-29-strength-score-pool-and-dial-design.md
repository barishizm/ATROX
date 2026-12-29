# Strength Score: a level nearer to real lifters, and the score at the top of Workout

29 December 2026. Asked for by the owner: "put the strength score on the Workout page instead of the man training at the
top; and the scores are still far too low, improve the model".

## Why the scores were low

Since D35 the middle of the scale was the level of experienced volunteers in strength studies. No arithmetic error, but not
what people log in a gym either: of the seven sources we can read, five put the middle lower.

## Approaches

| | What the score compares with | Bench 80 kg × 4, man of 85 kg | Trade-off |
|---|---|---|---|
| **A (picked by the owner)** | All seven sources, one equal vote each | 38 → about 50 | No source decides alone; the sources disagree, so the band is wider |
| B | Apps with logged sets only | higher still | Ignores measured 1RMs |
| C | Keep D35 | 38 | The complaint stays |

## The model (bundle 1.0.2)

- `pool.py`: per sex, lift and body weight the percentile of an e1RM is the plain mean of what each source gives it. All
  sources are brought to one unit first, the e1RM of a logged set in our own rep curves.
- δ and κ are fitted to that pool; κ per sex. The bundle's schema does not change.
- Age: GymStreak and Strength Level averaged, Strength Level's decline beyond 54.
- Overhead press ratios lowered a little (0.65 → 0.62 of the bench), from the same apps.
- Scores an older model left behind are worked out again once, on their own days; otherwise the new ruler would read as "+13
  points in 30 days".

## The page

First picked: "big score + day", a new layout. The owner then asked for the old card moved to the top, saw it, and took away
everything but the dial and the number: no card, title, share button, sentence or "See your analysis".

```
Salı 29 Aralık      ▦  ↺  ⋯
[ Bugün | Programlar ]
        ( dial )
           58
      Push Day            (or DİNLENME GÜNÜ)
 Pt Sa Ça Pe Cu Ct Pz
   [        Başla        ]
```

- `StrengthScoreDial` stands first on training days, rest days and before the first program. A provisional or missing score says
  briefly what it needs; VoiceOver still hears the name and the level.
- Under the dial, centred, only the name of the workout or that it is a rest day (owner's words). Start stands under the week; on
  a rest day "Pick a workout" (lists the days of the programs) or "Do cardio" stand there instead.
- The photograph at the top goes; the ones on program cards stay.

## Not in this change

Other exercise ratios, the correlation used when lifts are combined, publishing the bundle or the catalog on the server.

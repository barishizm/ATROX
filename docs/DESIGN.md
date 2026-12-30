# ATROX app: design system

How the iOS app looks, moves and feels. It writes down the direction settled in `00-KARARLAR.md` (16 to 16k) and
`superpowers/specs/2026-12-22-app-redesign-design.md` and adds what was missing: motion, haptics and state changes.
Where this file and `00-KARARLAR.md` disagree, `00-KARARLAR.md` wins. (`DESIGN.md` in the root is the website's.)

## Direction

**Night gym.** (Since 22 December 2026, decision B11; it replaces "an athlete's logbook" and 16b/16d.) A dark room, one cool lamp
from the left, one warm lamp from the right. A photograph opens every page that is about a training day; the Workout tab
opens with the dial of the strength score (16o). The numbers stand first, in plain SF Pro, on charcoal surfaces that catch light on their upper edge. One button is
white: the next thing to do. (Since 26 December 2026, 16k: no brand hue; the colour on a page comes from the photograph and the data.)

- **Photographs** (`TrainingArt`, `PhotoHero`, `ListHeroPicture`, `PhotoCard`, `TrainingThumb`): a day's picture follows from its
  muscles. Words stand on the dark lower part, always white, in both appearances. Never two different pictures for one day. The first setup
  has photographs of its own, one light and one place, faces turned away.
- **Ground**: pure black in the dark appearance, no light behind figures (16r). Only the page of ATROX Pro has lamps (16t).
- **Surfaces** (`dsSurface`): one charcoal gradient and a lit edge for cards. No glass, no card in a card.
- **Glass** (`.dsGlass`, `DSToolbarItem`, `dsControlGlass`, `dsGlassChip`): only for what is pressed; see Buttons.
- **Docked panels** (`dockPanel`): rest bar, keypad and undo rise over the page with round shoulders.
- **RIR scale** (`RirPicker`): one track from a very dark blue (`effortHard`, nothing left) to grey (`effortEasy`), a dot per half step, a white thumb
  and one line saying what the stop means. It stands right above the keypad's keys while repetitions are typed, and in "Add set".
- **Shadow**: buttons (`dsLift`, part of the glass family) and, lighter, cards (`dsSurface`, `dsCardShadow`) lie a little above the page.
  A button's shadow is cut out under the glass, which would turn grey. None for rows, the tab bar and the thumb of a switch.
  It ends within 8 pt, so controls stand at least that far apart; closer ones (weekdays, camera zoom) pass `lifts: false`.
- **Tab bar**: icons only, straight on the background, no card or shadow; a soft square stands behind the selected one
  (16g). On wide windows it is a raised column with names beside the pages.

The scene: a phone on a bench or in one sweaty hand, under gym light, looked at for two seconds between sets. So: large
numbers, one obvious next action, targets a thumb hits without aiming, nothing to wait for.

Test for every element: does it help someone log, compare or decide? If not, it goes.

- **Mascot** (`MascotView`, `MascotState`): one character in layers, alive by the clock (blink, look, a rep, a snore). It stands on
  empty pages, at the first score, on the streak and in the weekly widget; never beside a number that has to be read, never on an
  error. It rests when it is not on screen and under Reduce Motion.
- **One picture grows into the next** (`ZoomLinks`): a photo card opens into the page that begins with the same photograph.

## The pages that carry the app

- **Workout** (`StrengthScoreDial`): the dial and the number come first, nothing around them. Under them, centred, the name
  of the day's workout, or REST DAY in wide shaded letters (`DSFont.restDay`); then the week, then one white button. The dial is there before the first program too.
- **First score** (`FirstScoreSteps`): one ruler for the weight, 100 dots that fill while it turns, then the reveal: number, level,
  how many of 100 are behind. What the button stored is what the reveal shows.
- **Live workout**: the next set is the only filled row. A check is drawn, a light runs over the line once, gold for a record. A
  lift that needs a weight and has none shows a dash and asks for it. The rest opens large on request (`RestStageView`): sixty
  marks, the next set, the plates.
- **Summary**: one large total that counts up, the offer of cardio (it only helps while the person is still there), records, what the session did to the score, then details. Done and Share at the thumb.
- **Under the day** (`TodaySummary`): the week in pairs of figures, each with its small picture; cardio and the weekly summary as rows.
  On a wide window the figures fill the column under the dial.
- **Analysis** (`MuscleHeadline`): the number with its level, a line that places it, then the figure; the muscles by level as one bar.
- **Recovery** (`RecoverySection`): what still rests with the time it needs, then every ready muscle with the day it last worked, the
  longest wait first.
- **Insight**: the muscle, exercise or symbol it is about, the finding as its title, its numbers as a picture, one line of advice and the way on.
- **Exercise, muscle, week, cardio**: figures in tiles first, lists after them. The week is changed in the card it belongs to.
- **Meal** (`MealDetailView`): the photograph fades into the page (`FadingPhoto`), the meal's total and its share of the day stand on that
  edge, then the macros, what was eaten, and what is usually eaten there, one tap each. What one tap logs carries the same "+", which
  turns into a tick (`FoodAddMark`).
- **Recipe card**: the photograph is the card; the name and the figures stand on its dark foot, as on the meals of the diary.
- **Fasting** (`FastingCard`): the day as a dial, midnight at the top; the planned hours are faint, the ones behind you full. The health
  warning is readable before a first fast.
- **Coach**: three starters as separate outlined buttons under the greeting, not rows in one card (the owner's choice).
- **Profile** (`ProfileDays`): the last year as dots, a column for each week: brass with a workout, white with food in the diary, half
  and half with both. As many weeks as fit, the older ones a swipe away; a tap says what a day was.
- **ATROX Pro** (`PaywallView`): one screen that does not scroll. The grey body between lamps that go through the level colours
  (`ProStage`, `LitFigure`), four things Pro adds in white lines like the tab bar (`ProBenefits`), two plans, the key, the price in a line,
  three links. The figure takes the room the words leave. It scrolls only for text too large for the screen, and then the key stays.
- **Goal**: where I am, where I want to be, a bar between them. One sentence about the date, only when there is one.
- **Recap** (`RecapStoryView`): one statement a page, turns by itself, held by a finger, ends in a card to share. Pages wait under
  Reduce Motion and VoiceOver.
- **Widgets**: the photograph of the day or the mascot, one number, nothing to press but the widget itself.
  Only Calories and water has buttons: "+" adds a cup without opening the app, Camera opens the camera.

## Wide windows (open iPhone Duo)

By size class and container, never by device. Tabs stand at the side, a page keeps a readable column (`readableWidth`), pages
that have two halves show them side by side (`PagePair`), the live workout keeps the rest beside the log. One `ShellLayout` for
both, so opening the phone rebuilds nothing. Check with `-debug-window 951x669` and `466x678`.

## Tokens (`DesignSystem/Tokens`)

| Token | Values | Use |
|---|---|---|
| `Spacing` | 2, 4, 8, 16, 24, 32, 48 | inside a group ≤ 8, between groups 16 to 24, between sections 32 |
| `Radius` | 10, 14, 16, 24, 32, continuous | field 10, button up to 14, control 16, card 24, hero and sheet 32 |
| `DSButtonShape` | corner = a quarter of the height, at most 14 | every button, chip and switch; capsules only for bars and badges |
| `HitTarget` | 44 minimum, 54 button | nothing tappable is smaller than 44 × 44 |
| `DSFont` | text 20, 17, 15, 13, 11; numbers 28, 20, 15 (at the default text size) | every text; SwiftLint (`free_font`) refuses a font named anywhere else |
| `DSHero` | title 28, number 40, stage 56, clock 88 | `dsHero` once per screen: the number or name the screen is about |
| `DSColor` | `Palette`, AA tested | see below |
| `DSMotion` | five curves | see Motion |
| `Haptics` | by meaning | see Haptics |

**Colour carries meaning, once.** White (ink on the light ground): the thing to press, numbers, done. Brass: what the user earned
(record, goal). Fire (red, orange, yellow): the streaks only, the flame of the days and the calendar of the weeks; ice (`ice*`): that streak while a freeze holds it. Electric blue (`xp`, `xpFill`): XP and the rank only, never a button. Level colours: only for a level, `level` for words and `levelFill` for shapes. Macros and water: their own tones, on
Calories. Grey: everything that explains a number. There is no brand hue, and no green for "good". Every value lives in `Palette` and
comes from `yayin/ui/palet.py`; a new tone is added there, not in a view. The lamps of ATROX Pro (`ProLight`) are the one colour that says
nothing: they are light, and nothing is written in them. White beside white says nothing, so a state
(chosen, done, ending) never rests on colour alone. On the body figure working muscles are lit, not tinted. Sheets stand on `DSColor.sheet`.

**Buttons.** One family (`DSGlassButtonStyle`).

| Kind | Look | For |
|---|---|---|
| `.dsGlass(.primary)` | the system's prominent glass, filled white (ink on light) | the one thing to do next; at most one on a screen |
| `.dsGlass(.clear)` | clear glass, no tint | every other action |
| `.dsGlass(.destructive)` | clear glass, words in the error colour | ends or deletes something |
| `DSToolbarItem(role:)`, `MenuGlyph` | the same two in a bar | bars; the system draws the glass |
| `dsGlassChip(isOn:)` | clear, filled when chosen | one of a few choices, round controls on a picture |
| `.dsKey(isHeld:)` | a key of grey metal with a body; it sinks into its bed and stays down while the purchase runs | buying ATROX Pro, nowhere else (16t) |

Neighbours stand in a `GlassEffectContainer`. No glass on glass, and none on a card, a row, a page or the tab bar. The glass takes its shade
from the colour scheme of the container.
Check with "Reduce Transparency", "Increase Contrast" and both ends of the iOS 27 slider (Settings, Appearance, Liquid Glass).

**Surfaces.** Black first, then the photograph, then cards. A card holds one thing: an exercise, a figure, a list. Never a card in
a card.

**Type.** (Since 24 December 2026, decision D44; compared in `yayin/yazi/secenekler.md`.) One family, SF Pro at its normal width,
semibold for names and bold for numbers; no condensed, heavy or black cut. Sizes come from the system text styles and follow
Dynamic Type; nothing is under 11 pt. What is read at arm's length between sets (weight, repetitions, rest) keeps the size it had or
is larger than the text around it. Labels are written like a sentence, never in capitals.

**Large text.** From the first accessibility size on, columns become rows (`AdaptiveRow`, `WorkoutFigure`) and pictures in lists
step aside. Bars, tabs and pages that cannot scroll stop growing at `accessibility1` or `accessibility2`; everything that scrolls grows to the end.

**Copy.** A clear title has nothing under it. A sentence stays only when it changes what the person does next; an explanation goes
behind "ⓘ" or to the page that is about it. Buttons have one to three words, titles one line, an empty page says what to do.
Consent, prices, health warnings and deletion keep every word they need. Turkish and English are each written on their own; Turkish is
usually the longer one, so it is the one to check for room.

## Motion

Apple's rule comes first: brief, precise, tied to what the finger did, and sparing where something happens often
([HIG Motion](https://developer.apple.com/design/human-interface-guidelines/motion)). In a workout the same gesture is made
30 times, so it gets the smallest answer that is still unmistakable.

Every animation answers one of these questions. If it answers none, it is removed:

1. **Did it register?** Press, check mark, key.
2. **Where did it come from, where did it go?** Keypad and rest bar rise from the edge they live on and leave the same way.
3. **What changed?** Numbers roll to the new value, the finished row settles, a bar grows from its old length.
4. **What is next?** The bright ring moves on to the next set.
5. **Was that special?** Record, streak, rank. Rare by definition; the only place for a flourish.

| Curve | Value | For |
|---|---|---|
| `DSMotion.press` | snappy 0.15 s | the finger is on it |
| `DSMotion.state` | snappy 0.2 s | something changed where it is: check, selection, colour, number |
| `DSMotion.move` | snappy 0.35 s | something moved, came or went: bars, rows, scrolling to the next set |
| `DSMotion.draw` | ease out 0.7 s | data drawn once when it appears: score, ring, chart |
| `DSMotion.celebrate` | spring 0.5 / 0.65 | records, streaks, ranks; the only one that overshoots |
| `DSMotion.loop(_:)` | ease in and out, forever | something is still running: thinking, listening, the mascot |

Rules:

- Written with `withMotion` / `dsAnimation` / `dsTransition` only; they fall back to a cut or a fade under Reduce Motion.
- The model never waits for an animation. The tap logs the set; the picture follows. Every animation can be interrupted.
- Leaving is never slower than arriving.
- Layout must not jump. A bar that appears pushes content in the same animation it arrives with.
- No entrance choreography on tabs or lists; a screen opens complete.
- No loops, except while something is really running (listening, thinking).
- Animate as deep in the tree as possible, with a `value:`; transforms and opacity before layout.
- Judge on a recording (`tools/autopilot/record.sh`, `strip.sh`), not in the head.

## Haptics

One meaning per pattern ([HIG Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)).

| Meaning | Pattern | Where |
|---|---|---|
| A value ticks | selection | keypad digits, steps, pickers, tabs, charts |
| Pressed, something opens or starts | light impact | buttons |
| The key goes down | heavy impact | the key of ATROX Pro |
| Picked up, long press answered | medium impact | plate calculator |
| Done and saved | success | food logged, workout saved |
| Not possible | error / warning | refused input; before something is destroyed |

The few moments that carry the app have a pattern of their own (`HapticMoment`, Core Haptics):

| Moment | How it feels |
|---|---|
| `setDone` | one hard knock and its echo: the bar on the rack |
| `record` | goes on from the knock and climbs in three steps |
| `restCount` / `restOver` | three, two, one, each firmer / two strong knocks, for a pocket |
| `xp` / `goal` | two light taps / three rising ones: a goal of the day, the streak |
| `rankUp` | a swell of 0.7 s, the burst together with the sparks |
| `countUp` / `reveal` | ticks that close up while a number is worked out / it stands |
| `water` | three soft drops, each fainter |
| `removed` / `restored` | a knock that falls away / the same the other way round: deleted, and back again |

A tap gets one pattern. Only `record` continues one, after the set's knock has ended. Nothing buzzes without the user or a
finished rest behind it. A device without a Taptic Engine plays the nearest system pattern. Everything goes through `Haptics` or
`.haptic(_:trigger:)`, never `sensoryFeedback`: only these ask the switch in Settings, which belongs to the device.

## Figures

(Since 30 December 2026; why: `superpowers/specs/2026-12-30-pages-that-say-something-design.md`.) **A number has company**: its goal, its
change, or a small picture of the last weeks.

| Piece | For |
|---|---|
| `FigureText` | a value with its units: digits large, units small and quiet ("1 h 04 min") |
| `FigureTile` in a `TilePair` | what it is, the value, its company at the foot (`tilePicture()` or `TileWords`). Two halves of one height; a single one takes the row |
| `MiniBars`, `MiniLine` | the last days or weeks: the current one bright, the others step back. `MiniLine(span:)` keeps a plateau flat |
| `MiniSegments`, `MiniShares`, `MeterBar` | so many of so many; a whole and its parts; one share |
| `MiniRange`, `MiniCompare` | where a value stands in its usual stretch; two or three values against each other |
| `MusclePicture` | a muscle in a list, as `ExerciseThumbnail` is an exercise |

- **Nothing hollow.** A value that does not exist is not drawn: no dash in a tile, no bar at zero for something never measured. If one
  action creates it, that action stands in its place (`PageOutline` for a whole page).
- **Nothing is said before it is known.** "None yet" waits until the data has been read; until then the place is kept, not filled.
- **Rows fill the width in equal parts**: two tiles, two halves, one full line. Neighbours have the same height, switches reach from edge to edge.
- **One title for a section**, and at its end at most a plain link ("All", `SectionLinkLabel`) or one round button.
- Mini pictures are plain shapes, not a `Chart` each, and carry no axis: the number beside them is the value.
- No `sparkles` symbol. What the AI made is named by what it is.

## Charts

Common forms, one series, one sentence that says what it means above the picture. Same picture in small and large. Selecting a
point answers with a value in the header and a selection tick. Each has an audio graph (`dsChartDescriptor`).

## States

Empty: say what will be here and offer the one action that fills it. Loading: keep the last content; otherwise the shape of the
page, no spinner in the middle, nothing that arrives in pieces. Error: what failed, what is safe, "Try again".

## Accessibility

Dynamic Type up to accessibility sizes changes layout, not only size. 4.5:1 for text. Colour never alone: level colours come
with their name, "done" with a check mark. VoiceOver reads one sentence per row and has an action for every swipe. Buttons are
`Button`s, not tap gestures.

## Quality gate for a change

1. Next to "before" on iPhone 14: clearly better, or it is reverted.
2. Turkish and English; dark and light; iPhone SE and Pro Max; accessibility XL.
3. Motion looked at frame by frame, also with Reduce Motion.
4. Logging a set takes no more taps than the table in `BACKLOG.md`.
5. A reviewer who has not seen the work reads it against this file.

Sources: Apple HIG (Motion, Playing haptics, Charting data); twostraws/SwiftUI-Agent-Skill and AvdLee/SwiftUI-Agent-Skill (MIT);
the impeccable skill's native and motion references.

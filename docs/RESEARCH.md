# Market research (autopilot, 2026-12-22)

Rules for this file: every claim carries its source; anything not found is "unknown". Store figures are from the US App
Store pages as fetched on 2026-12-22. Blogs run by competing apps are marked (competitor).

## Competitors

| App | Rating (count) | Price | Free tier | Known for |
|---|---|---|---|---|
| [Hevy](https://apps.apple.com/us/app/id1458862350) | 4.9 (110K) | $2.99/mo (a $3.99 tier is also listed), $23.99/yr, $74.99 lifetime | 4 routines, 7 custom exercises, 3 months of stats ([review](https://aitoolsbakery.com/blog/hevy-review/)) | Free tier, social feed, exercise videos |
| [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577) | 4.9 (109K) | $4.99/mo, $29.99/yr, $99.99 lifetime | Unlimited workouts, 3 routines (store page) | Fast logging, watch app |
| [Fitbod](https://apps.apple.com/us/app/id1041517543) | 4.8 (293K) | $12.99 to $15.99/mo, $79.99 to $95.99/yr | unknown | Generated workouts |
| [JEFIT](https://apps.apple.com/us/app/jefit-workout-planner-gym-log/id449810000) | 4.8 (48K) | $12.99/mo, $69.99/yr | unknown | Exercise library, adaptive plan |
| [Boostcamp](https://apps.apple.com/us/app/boostcamp-gym-workout-planner/id1529354455) | 4.9 (12K) | $14.99/mo, $59.99 to $79.99/yr (tiers not labelled) | Logging and programs, no ads | Coach programs, auto-progression (Pro) |
| [Setgraph](https://apps.apple.com/us/app/setgraph-workout-tracker/id1209781676) | 4.7 (6.3K) | $9.99/mo, $59.99/yr, $199.99 lifetime | unknown | Quick logging, plate math |
| [HeavySet](https://apps.apple.com/us/app/heavyset-gym-log-1rm-tracker/id1171500310) | 4.6 (1.3K) | $19.99/yr, $49.99 lifetime | Everything except performing routines | Weight suggestions, supersets, tempo |
| [Fitlist](https://apps.apple.com/us/app/-/id696350076) | 4.7 (11K) | $3.99/mo, $24.99/yr (read from a summary, less certain) | unknown | Simplicity |
| StrengthLog | unknown (page not readable) | unknown | Unlimited logging and custom exercises, per [a roundup](https://www.getgymledger.com/blog/best-app-to-track-workouts) (competitor) | Generous free tier |

### Our price (2026-12-27)

Yearly $39.99 with a 7-day free trial, monthly $9.99; Türkiye ₺799.99 and ₺149.99, set by hand (Apple's conversion gave ₺2,499.99 and
₺599.99). Reasons: logging is free here, so Pro sells the coach and the forecasts and belongs between the plain loggers ($24 to $30 a
year) and the generated-workout apps ($60 to $96). RevenueCat puts the category near [$39.94 a year and $9.99 a
month](https://www.revenuecat.com/state-of-subscription-apps). About $10 a year would leave little: ten coach messages a day cost about
$4.75 a year (estimate from `04-AI-KOC.md`, not measured). No invented "80% off": Apple has [rejected a one-time offer after
onboarding](https://developer.apple.com/forums/thread/768912).

## What lifters ask for and complain about

The store pages show only four to six reviews per app, so these are signals, not statistics.

- **Taps per set.** "Too many taps to log a set" is called the most common complaint in a [synthesis of Reddit
  threads](https://www.corahealth.app/blog/best-workout-tracker-reddit) (competitor; the method is not verifiable).
  [Setgraph](https://apps.apple.com/us/app/setgraph-workout-tracker/id1209781676) reviewers praise fast logging and
  complain about a small add-set button.
- **Lost data and freezes.** [JEFIT](https://apps.apple.com/us/app/jefit-workout-planner-gym-log/id449810000): freezes and
  lost logs. [Boostcamp](https://apps.apple.com/us/app/boostcamp-gym-workout-planner/id1529354455): lost data on weak
  connections, freeze on finishing. [Fitlist](https://apps.apple.com/us/app/-/id696350076): crashes mid-workout.
- **Supersets and timers that misbehave.** [Fitlist](https://apps.apple.com/us/app/-/id696350076): superset and timer
  glitches, no way to delete a single set.
- **Rigid exercise database.** [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577): types
  cannot be changed. [Hevy](https://apps.apple.com/us/app/id1458862350): no volume for bodyweight exercises.
- **Plate calculator** covers only common bars: [Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577).
- **Subscriptions.** Cost ([Strong](https://apps.apple.com/us/app/strong-workout-tracker-gym-log/id464254577)); billing and
  refund complaints and lost history after cancelling ([Fitbod reviews](https://www.trustpilot.com/review/fitbod.me)).
- **Getting data out and in.** Strong's CSV export cannot be imported again, per
  [a review](https://www.sensai.fit/blog/strong-app-review-2026) (competitor). HeavySet offers CSV import and export.
- **Bloat.** Hevy "overbuilt", social features polarising, per the
  [same synthesis](https://www.corahealth.app/blog/best-workout-tracker-reddit) (competitor).

## Second look (2026-12-22, 10:50)

- Hevy completes a set from its [Live Activity](https://www.hevyapp.com/features/live-activity/), has an automatic
  [rest per exercise](https://www.hevyapp.com/features/workout-rest-timer/) and reorders exercises from the exercise menu
  ([features](https://www.hevyapp.com/features/exercise-programming-options/)). ATROX has all three since this run.
- Asked for on other apps' boards: a rest timer on the Lock Screen
  ([Caliber](https://feedback.caliberstrong.com/b/7vz226vy/feature-ideas/rest-timer-on-iphone-lock-screen)) and a rest per
  exercise ([Bevel](https://bevel.canny.io/feature-requests/p/rest-timer-between-sets)). No public board of Hevy with votes was
  found.
- [Hevy](https://apps.apple.com/il/app/id1458862350) logs duration exercises. ATROX cannot log a plank: a set needs repetitions
  (BLOCKED X6).
- Retention after the first workout: only [unsourced numbers](https://dev.to/paywallpro/fitness-app-onboarding-guide-data-motivation-completion-an0)
  found; unknown.

## Apple rules that apply

From the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (sections after 2.5.8 were read
as a summary, so check the wording before quoting):

| Rule | Meaning for ATROX | State |
|---|---|---|
| 5.1.1(v) Account sign-in | Apps without significant account features must work without a login. Logging a workout needs no account. | Met since 2026-12-22: "Continue without an account". |
| 5.1.1(v) Deletion | Account deletion inside the app, social credentials revocable. | In place (`delete-account`, Apple token revocation) |
| 5.1.2 AI sharing | Name the AI vendor and get permission before any data is sent. | In place (consent screens naming DeepSeek) |
| 5.1.3 Health | No advertising or data mining use of Health data. | In place |
| 1.2 User content | Filter, report, block, contact information. | In place; moderation contact is a release task |
| 1.4.1 | Health-style claims need disclosed method and a doctor reminder. | "How it works" and disclaimer exist |
| 2.1 | Demo account or demo mode for the reviewer. | Release task |
| 2.3.7 | No prices in metadata. | To check in the listing draft |
| 4.8 | Google login needs an equivalent private option. | Sign in with Apple exists |
| 3.1.2 and the [subscriptions page](https://developer.apple.com/app-store/subscriptions/) | Name, duration, content, full renewal price as the most prominent price, restore, Terms and Privacy links, trial length and price after it. | To verify on the paywall |

From the Human Interface Guidelines:

- [Onboarding](https://developer.apple.com/design/human-interface-guidelines/onboarding): keep it fast and optional,
  postpone nonessential setup, give defaults, ask for permissions when the feature is first used, let people use the app
  before asking for a purchase or a rating. ATROX asks a second questionnaire (food) on top of the first screen.
- [Workouts](https://developer.apple.com/design/human-interface-guidelines/workouts): large, high-contrast type readable
  while moving; keep unrelated parts of the app out; summary at the end; ask about very short sessions.
- [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities): end when the task
  ends, at most one interactive element for an essential action, no more than two seconds of animation.
- [Dark mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode): the system setting should drive
  the appearance; at least 4.5:1 contrast.
- [Haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics): documented meanings only,
  consistent, not overused, and never the only signal.

## App Store search and listing

- Name and subtitle: 30 characters each. Keywords: 100 characters, commas without spaces, no words repeated from the name
  or subtitle, no plurals of used words ([search](https://developer.apple.com/app-store/search/),
  [product page](https://developer.apple.com/app-store/product-page/)).
- Ranking uses text relevance and behaviour (downloads, ratings, reviews); promotional text does not count
  ([search](https://developer.apple.com/app-store/search/)).
- Up to three screenshots can appear in search results, so the first three carry the message
  ([product page](https://developer.apple.com/app-store/product-page/)).
- The rating prompt may be shown at most three times in 365 days
  ([product page](https://developer.apple.com/app-store/product-page/)).

## Export formats of the two biggest loggers

- **Hevy**: one row per set; `title, start_time, end_time, description, exercise_title, superset_id, exercise_notes,
  set_index, set_type, weight_kg (or weight_lbs), reps, distance_km (or distance_miles), duration_seconds, rpe`
  ([sample](https://github.com/matanabudy/workout-data-sync/blob/main/examples/hevy_export_sample.csv),
  [guide](https://thetaperapp.com/articles/how-to-export-hevy-data/)).
- **Strong**: one row per set; `Date, Workout Name, Duration, Exercise Name, Set Order, Weight, Reps, Distance, Seconds,
  Notes, Workout Notes, RPE`; newer versions use semicolons, quote every value and add `Workout #`
  ([format notes](https://github.com/smyrick/sugarwod-to-hevy/blob/main/docs/STRONG_FORMAT.md),
  [semicolon report](https://github.com/DuarteSantos8/openGym/pull/396),
  [guide](https://gymlog.info/analyze/strong-workout-data/)).
- Neither app can import its own export ([Strong](https://github.com/smyrick/sugarwod-to-hevy/blob/main/docs/STRONG_FORMAT.md),
  [Hevy](https://griptapp.com/help/export-workouts-from-hevy)).

## Conclusions

**Target user.** Someone who already trains with weights two to five times a week, logs or wants to log every set, and asks
"am I strong for my size, and what should I lift next?" Turkish and English speaking.

**Position.** The training log that tells you where you stand. The others record or generate; ATROX records as fast as the
fastest and then answers the question with a calibrated percentile and the next target.

**What makes it different**
1. Strength score as a percentile of comparable gym-goers, computed on the device, with its confidence shown.
2. Every set starts from a reasoned next target, not from an empty field.
3. A coach that has read the log and only changes it with consent.
4. No limit on routines, workouts or history in the free tier, where Hevy and Strong cap routines.

**What the evidence asks for next**
1. Never lose a workout (the most serious complaint about others, and two real holes found here).
2. Fewer taps per set, supersets that follow the lifter.
3. Start without an account.
4. Bring your history: import from Strong and Hevy, which also makes the score meaningful on day one.
5. Get your data out in a format other tools read.

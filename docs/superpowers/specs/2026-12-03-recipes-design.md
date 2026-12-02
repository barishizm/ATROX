# Recipes tab — design

Date: 2026-12-03 · Branch: `barishizm/calories-vertical-blocks` · Status: draft for approval

## Intent

The Nutrition screen has a Diary | Recipes switch, but Recipes only shows a "coming soon" empty state
(`NutritionRootView.swift`, `docs/EKRAN-DENETIMI.md`). This design fills it with 25 healthy, whole-food recipes
suited to people who train, from world cuisines with a lean towards Turkish food. Every recipe uses the same page
template and carries difficulty and time tags, so the app can recommend recipes from the answers the user already
gave in the nutrition quiz (cooking skill, time to cook, diet). Those answers are saved today
(`NutritionPreferences`) but nothing reads them.

## Goals

- 25 recipes: 12 Turkish, 13 from other cuisines (table below).
- One recipe page template used by every recipe.
- Tags: difficulty (easy / medium / hard), time band (quick / medium / relaxed), diet (anything / vegetarian /
  vegan), course (breakfast / soup / main / side / bowl), cuisine.
- "For you" recommendations from the quiz answers.
- Per-serving calories and macros, and an "Add to diary" button that logs a serving.
- A good photo per recipe; recipes without a photo show a designed placeholder until the user supplies one.
- Turkish and English throughout.

## Non-goals

Server-side recipe storage or sync, favourites, search, user-written recipes, micronutrients, shopping lists,
meal plans, a new `recipe` food source (needs a migration; goes to Ertelenenler).

## Anti-goals

- A "vegan" recipe that contains an animal product. Diet tags are derived from ingredients, never typed by hand.
- Made-up nutrition numbers. Macros are computed from gram amounts and reference values, never estimated per dish.
- A photo that shows a different dish. A blank placeholder is better than a near-miss.
- Protein powders or processed shortcuts. Whole foods only (canned beans and tomatoes are fine).

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Bundled JSON catalog in the app, like `catalog.v2.json`; photos bundled | Works offline, no backend work, proven pattern. Adding recipes needs an app update. |
| B | Supabase table + Storage photos | Recipes ship without app updates, but needs migration, RLS, pgTAP, caching, offline state. Too much for 25. |
| C | Swift array + String Catalog keys (like `CommonFoods`) | Thousands of translation keys for steps and ingredients; bloats `Localizable.xcstrings`. |

The user picked A. The JSON follows a schema that could later be loaded into a Supabase table unchanged.

## Data pipeline

```
tools/recipes/ingredients.json   per-100 g reference values (USDA FoodData Central SR Legacy; fdc id per row),
                                 TR/EN names, animal flags (meat, fish, egg, dairy, honey)
tools/recipes/recipes.json       the 25 recipes: grams per ingredient, servings, minutes, difficulty, course,
                                 TR/EN name, summary, steps, tips
tools/recipes/build_recipes.py   validates, computes per-serving kcal/P/C/F, derives diet tags,
                                 writes ios/App/Resources/recipes.v1.json (sorted keys, stable output)
tools/recipes/test_build_recipes.py
```

- `App/Resources` is bundled flat (as `ExerciseThumbs` are), so the app loads `recipes.v1.json` and
  `recipe-<id>.jpg` from the bundle root. No `project.yml` change.
- Two ingredients have no SR Legacy entry (gochujang, rice paper). They use a label average and are marked
  `"source": "label"` in `ingredients.json`.
- Diet derivation: any meat or fish → anything; egg, dairy or honey → vegetarian; none → vegan.
- Time band from active minutes (hands-on plus cooking), matching the quiz labels: quick ≤ 15, medium ≤ 45,
  relaxed > 45. Waiting that needs no work (overnight soaking, marinating) is stored separately as `wait` and
  shown as "Plan ahead: soak overnight". Overnight oats is therefore quick (5 min of work) with a plan-ahead note.

## App code

- **DataKit/Nutrition** (testable with `swift test`, no simulator):
  - Move `CookingSkill`, `CookingTime`, `DietStyle` here from `NutritionOnboardingModel.swift` (public, same raw values,
    so saved preferences keep decoding).
  - `Recipe`, `RecipeCatalog` (decoder), `RecipeRecommender`.
- **App/Features/Nutrition**: `RecipesView` (list), `RecipeCard`, `RecipeDetailView` (the template),
  `RecipePhoto` (bundle lookup + placeholder), `RecipesModel` (`@Observable`).
- Recipe text is picked by the **app** language, the way `CommonFood.name(in:)` does, not the device language.
- UI chrome strings (filter names, "Add to diary", "Plan ahead", section titles) go into `Localizable.xcstrings`
  as insertions only, never a full rewrite.

## Recommendation rules

A recipe matches when: its diet fits (vegan ⊂ vegetarian ⊂ anything), difficulty ≤ skill
(beginner→easy, comfortable→medium, expert→hard) and time band ≤ time answer.
If fewer than 4 match: relax time first, then skill. Never relax diet.
If the quiz was skipped (`NutritionPreferences.load` returns nil): no "For you" row; a small card offers the
quiz instead, and the list shows everything.
Order inside "For you": course fit for the time of day (breakfast before 11:00), then protein per 100 kcal.

With the 25 below, the strictest cell (vegan + beginner + 15 min) has 3 matches before relaxing.

## Screens

**List (Recipes tab)**

```
┌──────────────────────────────────┐
│ For you            (from quiz)   │
│ [card][card][card] →  carousel   │
│ [All] [Quick] [Easy] [Vegan] …   │  filter chips: time, difficulty, diet, cuisine
│ ┌──────┐ ┌──────┐                │
│ │photo │ │photo │   2-col grid   │
│ │Name  │ │Name  │                │
│ │15dk·Kolay·32g P│               │
└──────────────────────────────────┘
```

**Recipe page (the template, same for all 25)**

```
┌──────────────────────────────────┐
│        hero photo / placeholder  │  placeholder: brand gradient, cuisine flag, dish initial
│ 🇹🇷 Türk · Ana yemek               │
│ İzmir Köfte                      │
│ ⏱ 70 dk  ◆ Orta  🌱 —  ⓘ Plan…   │  tag chips
│ ┌ 407 kcal │ 31 P │ 31 K │ 18 Y ┐│  per serving
│ Portion  [–] 2 [+]               │  scales ingredient grams
│ Malzemeler  … gram, in user units│
│ Hazırlanışı  1. … 2. … 3. …      │
│ İpucu (sporcu notu)              │
│ [   Günlüğe ekle (1 porsiyon)  ] │  meal picker → FoodEntryInput, source .manual
└──────────────────────────────────┘
```

Design system tokens and the three brand colours; Liquid Glass for the sticky button.

## The 25 recipes

Per-serving values from the draft script (final numbers come from `build_recipes.py`).

| # | Recipe (TR / EN) | Cuisine | Course | Difficulty | Active min | Band | Wait | Diet | kcal | P g |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Menemen | TR | breakfast | easy | 15 | quick | | vegetarian | 226 | 15 |
| 2 | Çılbır | TR | breakfast | medium | 15 | quick | | vegetarian | 274 | 25 |
| 3 | Mercimek çorbası / Red lentil soup | TR | soup | easy | 35 | medium | | vegan | 312 | 16 |
| 4 | Nohutlu kısır / Bulgur salad with chickpeas | TR | side | easy | 20 | medium | | vegan | 327 | 11 |
| 5 | Piyaz / White bean salad | TR | side | easy | 15 | quick | | vegan | 332 | 16 |
| 6 | Zeytinyağlı taze fasulye / Green beans in olive oil | TR | side | easy | 45 | medium | | vegan | 175 | 4 |
| 7 | Nohutlu ıspanak / Spinach with chickpeas | TR | main | easy | 30 | medium | | vegan | 341 | 16 |
| 8 | Tavuk şiş, bulgur pilavı / Chicken skewers, bulgur pilaf | TR | main | medium | 40 | medium | marinate | anything | 607 | 58 |
| 9 | Fırında levrek / Baked sea bass with vegetables | TR | main | easy | 40 | medium | | anything | 408 | 42 |
| 10 | İzmir köfte | TR | main | medium | 70 | relaxed | | anything | 407 | 31 |
| 11 | Etli kuru fasulye / White beans with beef | TR | main | medium | 100 | relaxed | overnight | anything | 410 | 35 |
| 12 | Mantı (lean beef, yoğurt) | TR | main | hard | 120 | relaxed | | anything | 536 | 35 |
| 13 | Overnight oats (soy milk, peanut butter) | International | breakfast | easy | 5 | quick | overnight | vegan | 543 | 21 |
| 14 | Greek yogurt bowl | GR | breakfast | easy | 5 | quick | | vegetarian | 457 | 32 |
| 15 | Salmon teriyaki bowl | JP | bowl | medium | 30 | medium | | anything | 754 | 46 |
| 16 | Chicken burrito bowl | MX | bowl | easy | 30 | medium | | anything | 703 | 49 |
| 17 | Chana masala | IN | main | medium | 35 | medium | | vegan | 561 | 20 |
| 18 | Chicken tagine, whole-wheat couscous | MA | main | medium | 75 | relaxed | | anything | 674 | 50 |
| 19 | Turkey bolognese, whole-wheat pasta | IT | main | easy | 35 | medium | | anything | 573 | 38 |
| 20 | Pad krapow (Thai basil chicken) | TH | main | easy | 15 | quick | | anything | 616 | 53 |
| 21 | Bibimbap | KR | bowl | hard | 60 | relaxed | | anything | 633 | 47 |
| 22 | Quinoa and black bean salad | PE | bowl | easy | 25 | medium | | vegan | 463 | 16 |
| 23 | Shrimp summer rolls | VN | main | medium | 30 | medium | | anything | 410 | 33 |
| 24 | Ginger tofu and broccoli | CN | main | easy | 15 | quick | | vegan | 623 | 45 |
| 25 | Baked falafel bowl with tahini | LB | bowl | medium | 60 | relaxed | overnight | vegan | 620 | 26 |

Hard recipes: 2 (mantı, bibimbap). Quick: 8. Vegan: 9. Vegetarian (incl. vegan): 13.
Low-protein sides (6, 4) carry a tip suggesting what to pair them with.

## Photos

- File per recipe: `ios/App/Resources/RecipePhotos/recipe-<id>.jpg`, about 1200 px long side, ≤ 250 KB.
  25 photos ≈ 5–6 MB of app size.
- The app finds a photo by recipe id; no JSON field. When the user sends photos later, they drop in by name.
- Sourcing: Unsplash and Pexels (licences allow in-app use without attribution). Each candidate is opened and
  checked to show the same dish. A list (recipe, URL, photographer, licence) goes to the user for an OK
  **before any download**. Recipes without a good match stay on the placeholder.
- `docs/00-KARARLAR.md` gets a row for the recipe-photo source; credits kept in `tools/recipes/photos.json`.

## Tests

- `tools/recipes/test_build_recipes.py`: 25 unique ids; TR and EN complete for every text; every ingredient known;
  kcal within 5 % of 4P + 4C + 9F; diet derivation (a honey or egg ingredient can never be vegan); every
  quiz combination (27 cells) gets ≥ 3 recipes before relaxing; committed JSON equals a fresh build.
- `DataKitTests`: catalog decoding with a fixture, recommender rules (match, relax order, never relax diet, nil
  preferences), serving scaling, old saved preferences still decode after the enum move.
- App: build + launch on the iPhone 14 simulator, screenshot list, detail, placeholder and "Add to diary".
  App test suite left to CI.

## Docs

`EKRAN-DENETIMI.md` Recipes row; the food-tracking spec's non-goal "meal plans/recipes" noted as lifted for
recipes; `00-KARARLAR.md` photo source row; `ILERLEME.md` Ertelenenler: `recipe` food source, server-hosted
recipes, favourites, search.

## Left to the builder

Step wording and tips for each recipe (TR first, then EN), exact chip styling, carousel card size, how the
placeholder draws the flag.

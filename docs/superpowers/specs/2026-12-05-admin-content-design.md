# Admin content management — design (approved 2026-12-05)

## Why
The owner (and later other trusted accounts) must add/edit/delete recipes, fix recipe photos, and correct food
calories/macros and barcodes from inside the app, without shipping an app update.

## Goals / non-goals
- Goals: server-enforced admin role; remote recipes merged over the bundled catalog; remote photos; curated foods
  (barcode and common-food overrides) consulted before Open Food Facts; admin-only editor UI.
- Non-goals: role levels (only `admin` for now; a `role` column can be added later), user-submitted recipes,
  automatic translation, a separate web panel.
- Anti-goal: hiding the UI is never the protection. Every write is checked by RLS.

## Approaches considered
- A (chosen) Direct PostgREST writes under RLS with `is_admin()`.
- B Edge Function gateway with the service role: more code and secret surface for the same guarantee.
- C Separate web panel: not "in the app".

## Server (Supabase)
- `admin_users(user_id pk → auth.users)`: RLS on, **no client policies that allow writes**; rows are added by SQL only.
  `is_admin()` (security definer, `search_path=''`) reads it. A signed-in user may only ask "am I admin" through
  `is_admin()`; they cannot read the table. Not JWT `user_metadata` (user-editable).
- `recipes(id text pk, doc jsonb, published bool, photo_path text, created_at, updated_at, deleted_at)`:
  read for `authenticated` when `published and deleted_at is null` (admins read all); write admin-only.
  `doc` has the same shape as one `recipes.v1.json` entry; CHECK enforces required keys and nutrition ranges.
- `curated_foods(id uuid pk, barcode text unique, common_id text unique, name, kcal/protein/carbs/fat per 100 g,
  serving_grams, created_at, updated_at, deleted_at)`: same read/write rules; CHECK on ranges, barcode format, and
  `barcode is not null or common_id is not null`.
- Storage bucket `recipe-photos` (public read, JPEG/WebP, ≤ 400 KB), insert/update/delete policies admin-only.
- `admin_audit` + trigger on the three tables: who, table, row id, action, time (written by the trigger only; admins
  can read it).
- `set_updated_at` trigger for delta sync. pgTAP: `037_admin_content`.

## Client
- DataKit `AdminContentClient` (PostgREST + Storage, user token): `isAdmin()`, list/upsert/delete recipes,
  upsert/delete foods, upload photo. Pure request-building is unit tested with a fake `Fetch`.
- `RemoteRecipeStore`: fetches changes since a stored cursor, caches them in a JSON file in Application Support;
  `RecipeCatalog.merge(bundled:remote:)` — remote wins by id, `deleted`/unpublished hides a bundled recipe.
- `CuratedFoodStore`: barcode lookup (remote → cached) before Open Food Facts; common-food overrides applied to
  `CommonFood.all`.
- Photo order: remote `photo_path` URL → bundled `recipe-<id>.jpg` → placeholder.
- Editor UI (shown only when `isAdmin()` is true): recipe form (TR+EN text, difficulty, minutes, cuisine, course,
  servings, ingredients name+grams, per-serving nutrition entered by hand, photo picker), delete, "Fix this
  product" on the barcode result. No server secrets in the app.

## Granting admin (documented in `supabase/README.md` and `docs/ADMIN.md`)
Once, in the Supabase SQL editor (service role): `insert into public.admin_users (user_id) select id from
auth.users where email = '<owner email>';`. Revoke by deleting the row; effect is immediate.

## Left to the builder
Exact form layout, localization keys, cache file format.

# Admin: managing recipes and foods from the app

Design: `docs/superpowers/specs/2026-12-05-admin-content-design.md`. Migration: `supabase/migrations/20261205100000_schema_33_admin_content.sql`.

## What an admin can do
- Recipes tab: **New recipe**; on a recipe page, the pencil edits or deletes it (TR/EN text, times, nutrition per serving, ingredients, photo).
  Remote recipes are laid over the bundled 25 by `id`; a deleted one is hidden; photos live in the public `recipe-photos` bucket.
- Recipes tab: **Fix food / barcode**; long-press a packaged product in Add Food and choose **Fix this product**. Corrections are
  stored per 100 g in `curated_foods`, looked up before Open Food Facts. A `common_id` (for example `banana`) corrects one of the 25 common foods.

## How admin is enforced
Only the server decides. `public.is_admin()` checks the `admin_users` table; every write policy on `recipes`, `curated_foods` and the
`recipe-photos` bucket requires it. The app asks `is_admin()` once and shows the editors only when it is true, but a normal account
that calls the API directly is refused by RLS (`supabase/tests/037_admin_content.test.sql`). `admin_audit` records every admin write.
No admin key or secret exists in the app or the repo.

## Granting yourself admin (once)
1. Apply the migration (`supabase db push`) and sign in to the app with your account at least once.
2. In the Supabase dashboard → SQL editor (runs as the service role), run:

```sql
insert into public.admin_users (user_id)
select id from auth.users where email = '<your sign-in email>';
```

3. Reopen the app. The Recipes tab now shows the admin buttons.

Revoke: `delete from public.admin_users where user_id = (select id from auth.users where email = '<email>');` — effective immediately.
Review activity: `select * from public.admin_audit order by at desc;`

-- Admin content management (docs/superpowers/specs/2026-12-05-admin-content-design.md).
--   admin_users     who is an admin. Rows are added by SQL only (service role / SQL editor); clients cannot write.
--   is_admin()      true for the signed-in user when they have a row in admin_users (revocable instantly)
--   recipes         remote recipes merged over the bundled catalog by id; soft delete (tombstone) hides one
--   curated_foods   corrected nutrition per barcode / common food, consulted before Open Food Facts
--   admin_audit     every admin write, filled by a trigger
--   recipe-photos   public-read bucket; only admins write
-- Admin rights are enforced here with RLS. Hiding the editor in the app is only convenience.

create table public.admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
-- A user may see only their own row. Nobody can write through the API.
create policy admin_users_select_own on public.admin_users for select to authenticated
  using (user_id = (select auth.uid()));
revoke all on public.admin_users from anon, authenticated;
grant select on public.admin_users to authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.admin_users where user_id = (select auth.uid()))
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

------------------------------------------------------------------------------
-- recipes
------------------------------------------------------------------------------
create or replace function public.recipe_doc_valid(doc jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when jsonb_typeof(doc) is distinct from 'object' then false
    when not (doc ?& array['cuisine', 'course', 'difficulty', 'active_minutes', 'servings', 'diet',
                           'per_serving', 'ingredients', 'translations']) then false
    when jsonb_typeof(doc -> 'per_serving') is distinct from 'object'
      or jsonb_typeof(doc -> 'ingredients') is distinct from 'array'
      or jsonb_typeof(doc -> 'translations') is distinct from 'object'
      or jsonb_typeof(doc -> 'active_minutes') is distinct from 'number'
      or jsonb_typeof(doc -> 'servings') is distinct from 'number'
      or jsonb_typeof(doc #> '{per_serving,kcal}') is distinct from 'number'
      or jsonb_typeof(doc #> '{per_serving,protein_g}') is distinct from 'number'
      or jsonb_typeof(doc #> '{per_serving,carbs_g}') is distinct from 'number'
      or jsonb_typeof(doc #> '{per_serving,fat_g}') is distinct from 'number'
      or jsonb_typeof(doc #> '{per_serving,grams}') is distinct from 'number' then false
    else (doc ->> 'difficulty') in ('easy', 'medium', 'hard')
      and (doc ->> 'course') in ('breakfast', 'soup', 'main', 'side', 'bowl')
      and (doc ->> 'active_minutes')::numeric between 1 and 600
      and (doc ->> 'servings')::numeric between 1 and 24
      and (doc #>> '{per_serving,kcal}')::numeric between 0 and 3000
      and (doc #>> '{per_serving,protein_g}')::numeric between 0 and 300
      and (doc #>> '{per_serving,carbs_g}')::numeric between 0 and 500
      and (doc #>> '{per_serving,fat_g}')::numeric between 0 and 300
      and (doc #>> '{per_serving,grams}')::numeric between 1 and 3000
      and jsonb_array_length(doc -> 'ingredients') between 1 and 60
      and doc #> '{translations,en}' is not null
      and length(doc::text) <= 40000
  end
$$;

create table public.recipes (
  id          text primary key,
  doc         jsonb not null,
  photo_path  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,

  constraint recipes_id_check check (id ~ '^[a-z0-9][a-z0-9_-]{1,59}$'),
  constraint recipes_doc_check check (public.recipe_doc_valid(doc)),
  constraint recipes_photo_path_check
    check (photo_path is null or photo_path ~ '^[a-z0-9][a-z0-9._-]{0,98}\.(jpg|jpeg|webp)$')
);
create index recipes_updated_at_idx on public.recipes (updated_at, id);
create trigger recipes_set_updated_at before insert or update on public.recipes
  for each row execute function public.set_updated_at();
alter table public.recipes enable row level security;
-- Everyone signed in reads every row, tombstones included (the app needs them to hide bundled recipes).
create policy recipes_select on public.recipes for select to authenticated using (true);
create policy recipes_insert_admin on public.recipes for insert to authenticated with check ((select public.is_admin()));
create policy recipes_update_admin on public.recipes for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.recipes from anon, authenticated;
grant select, insert, update on public.recipes to authenticated;

------------------------------------------------------------------------------
-- curated_foods
------------------------------------------------------------------------------
create table public.curated_foods (
  id            uuid primary key default gen_random_uuid(),
  barcode       text unique,
  common_id     text unique,
  name          text not null,
  kcal_100g     numeric(6, 1) not null,
  protein_100g  numeric(5, 1) not null default 0,
  carbs_100g    numeric(5, 1) not null default 0,
  fat_100g      numeric(5, 1) not null default 0,
  serving_grams numeric(6, 1),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,

  constraint curated_foods_key_check check (barcode is not null or common_id is not null),
  constraint curated_foods_barcode_check check (barcode is null or barcode ~ '^[0-9]{8,14}$'),
  constraint curated_foods_common_id_check check (common_id is null or common_id ~ '^[a-z0-9_]{1,40}$'),
  constraint curated_foods_name_check check (length(name) between 1 and 120),
  constraint curated_foods_kcal_check check (kcal_100g between 0 and 900),
  constraint curated_foods_macros_check check (
    protein_100g between 0 and 100 and carbs_100g between 0 and 100 and fat_100g between 0 and 100
    and protein_100g + carbs_100g + fat_100g <= 100.5),
  constraint curated_foods_serving_check check (serving_grams is null or serving_grams between 1 and 5000)
);
create index curated_foods_updated_at_idx on public.curated_foods (updated_at, id);
create trigger curated_foods_set_updated_at before insert or update on public.curated_foods
  for each row execute function public.set_updated_at();
alter table public.curated_foods enable row level security;
create policy curated_foods_select on public.curated_foods for select to authenticated using (true);
create policy curated_foods_insert_admin on public.curated_foods for insert to authenticated with check ((select public.is_admin()));
create policy curated_foods_update_admin on public.curated_foods for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.curated_foods from anon, authenticated;
grant select, insert, update on public.curated_foods to authenticated;

------------------------------------------------------------------------------
-- admin_audit
------------------------------------------------------------------------------
create table public.admin_audit (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  admin_id   uuid,
  table_name text not null,
  row_id     text not null,
  action     text not null
);
alter table public.admin_audit enable row level security;
create policy admin_audit_select_admin on public.admin_audit for select to authenticated using ((select public.is_admin()));
revoke all on public.admin_audit from anon, authenticated;
grant select on public.admin_audit to authenticated;

create or replace function public.admin_audit_row()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row jsonb := to_jsonb(new);
  v_action text := case
    when tg_op = 'INSERT' then 'insert'
    when new.deleted_at is not null and old.deleted_at is null then 'delete'
    else 'update' end;
begin
  insert into public.admin_audit (admin_id, table_name, row_id, action)
  values ((select auth.uid()), tg_table_name, v_row ->> 'id', v_action);
  return new;
end;
$$;
revoke all on function public.admin_audit_row() from public, anon, authenticated;
create trigger recipes_audit after insert or update on public.recipes
  for each row execute function public.admin_audit_row();
create trigger curated_foods_audit after insert or update on public.curated_foods
  for each row execute function public.admin_audit_row();

------------------------------------------------------------------------------
-- recipe-photos bucket: public read (bucket flag), admin-only writes
------------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('recipe-photos', 'recipe-photos', true, 409600, array['image/jpeg', 'image/webp'])
on conflict (id) do update
  set public = excluded.public, file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy recipe_photos_insert_admin on storage.objects for insert to authenticated
  with check (bucket_id = 'recipe-photos' and (select public.is_admin()));
create policy recipe_photos_update_admin on storage.objects for update to authenticated
  using (bucket_id = 'recipe-photos' and (select public.is_admin()))
  with check (bucket_id = 'recipe-photos' and (select public.is_admin()));
create policy recipe_photos_delete_admin on storage.objects for delete to authenticated
  using (bucket_id = 'recipe-photos' and (select public.is_admin()));

-- Uploading to storage inserts the object and reads it back, which needs a SELECT policy as well; without it an
-- admin's upload fails with "new row violates row-level security policy". Admins only; the bucket stays public-read.
create policy recipe_photos_select_admin on storage.objects for select to authenticated
  using (bucket_id = 'recipe-photos' and (select public.is_admin()));

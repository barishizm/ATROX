-- Admin content: only admins write recipes / curated foods / recipe photos; everyone signed in reads; anon nothing.
begin;
select plan(21);
select tests.create_two_users();
insert into public.admin_users (user_id) values (tests.user_a());

-- A is admin, B is not.
select tests.authenticate_as(tests.user_a());
select is(public.is_admin(), true, 'admin is recognised');
select is((select count(*)::int from public.admin_users), 1, 'an admin sees only their own admin row');
select lives_ok($$insert into public.recipes (id, doc) values ('menemen-x', '{"active_minutes": 15, "course": "breakfast", "cuisine": "TR", "diet": "vegetarian", "difficulty": "easy", "ingredients": [{"grams": 200, "id": "egg", "name": {"en": "Eggs", "tr": "Yumurta"}, "note": {"en": "4 large", "tr": "4 adet"}}, {"grams": 300, "id": "tomato", "name": {"en": "Tomatoes", "tr": "Domates"}, "note": {"en": "3 medium", "tr": "3 orta boy"}}, {"grams": 120, "id": "green_pepper", "name": {"en": "Green peppers", "tr": "Yeşil biber"}, "note": {"en": "4 long green peppers", "tr": "4 sivri biber"}}, {"grams": 10, "id": "olive_oil", "name": {"en": "Olive oil", "tr": "Zeytinyağı"}, "note": {"en": "2 tsp", "tr": "1 tatlı kaşığı"}}], "per_serving": {"carbs_g": 9.3, "fat_g": 14.9, "grams": 315, "kcal": 226, "protein_g": 14.4}, "servings": 2, "translations": {"en": {"name": "Menemen", "steps": ["Slice the peppers into thin rings; peel the tomatoes and dice them.", "Heat the olive oil in a pan and cook the peppers for 3–4 minutes until soft.", "Add the tomatoes and cook over medium heat for 5–6 minutes until most of the juice has gone; season with salt and chilli flakes.", "Crack in the eggs, stir gently a few times and take the pan off the heat while the eggs are still soft.", "Serve hot with whole-wheat bread."], "summary": "Turkish scrambled eggs softly cooked with tomatoes and peppers: quick, filling and high in protein.", "tip": "After training, add a bowl of Greek yogurt for about 10 g more protein."}, "tr": {"name": "Menemen", "steps": ["Biberleri ince halkalar halinde doğra, domatesleri kabuğunu soyup küp küp kes.", "Zeytinyağını tavada ısıt, biberleri 3–4 dakika yumuşayana kadar kavur.", "Domatesleri ekle, suyunu çekene kadar orta ateşte 5–6 dakika pişir; tuz ve pul biberle tatlandır.", "Yumurtaları tavaya kır, birkaç kez yavaşça karıştır ve yumurtalar sulu kıvamdayken ocaktan al.", "Tam buğday ekmeğiyle sıcak servis et."], "summary": "Domates ve biberle yumuşak pişen klasik Türk kahvaltısı; hızlı, doyurucu ve protein dolu.", "tip": "Antrenman sonrası için bir kase süzme yoğurt eklersen protein 10 g kadar artar."}}, "wait": null}'::jsonb)$$, 'admin adds a recipe');
select lives_ok($$update public.recipes set deleted_at = now() where id = 'menemen-x'$$, 'admin soft-deletes a recipe');
select lives_ok($$insert into public.curated_foods (barcode, name, kcal_100g, protein_100g, carbs_100g, fat_100g)
  values ('8690000000017', 'Test bar', 400, 10, 50, 15)$$, 'admin adds a curated food');
select is((select count(*)::int from public.admin_audit), 3, 'each admin write is audited');
select throws_ok($$insert into public.recipes (id, doc) values ('bad-doc', '{"cuisine":"TR"}'::jsonb)$$,
  '23514', null, 'a recipe without the required fields is rejected');
select throws_ok($$insert into public.curated_foods (barcode, name, kcal_100g) values ('123', 'Short code', 100)$$,
  '23514', null, 'a malformed barcode is rejected');
select throws_ok($$insert into public.curated_foods (barcode, name, kcal_100g, protein_100g, carbs_100g, fat_100g)
  values ('8690000000024', 'Impossible', 100, 60, 60, 10)$$, '23514', null, 'macros above 100 g per 100 g are rejected');

select lives_ok($$insert into storage.objects (bucket_id, name, owner_id) values ('recipe-photos', 'a.jpg', tests.user_a()::text)$$,
  'admin uploads a recipe photo');

select tests.authenticate_as(tests.user_b());
select throws_ok($$insert into storage.objects (bucket_id, name, owner_id) values ('recipe-photos', 'b.jpg', tests.user_b()::text)$$,
  '42501', null, 'a normal user cannot upload a recipe photo');
select is(public.is_admin(), false, 'a normal user is not an admin');
select is((select count(*)::int from public.admin_users), 0, 'a normal user cannot read admin_users');
select is((select count(*)::int from public.recipes), 1, 'a normal user reads recipes (tombstones included)');
select throws_ok($$insert into public.recipes (id, doc) values ('hack', '{"active_minutes": 15, "course": "breakfast", "cuisine": "TR", "diet": "vegetarian", "difficulty": "easy", "ingredients": [{"grams": 200, "id": "egg", "name": {"en": "Eggs", "tr": "Yumurta"}, "note": {"en": "4 large", "tr": "4 adet"}}, {"grams": 300, "id": "tomato", "name": {"en": "Tomatoes", "tr": "Domates"}, "note": {"en": "3 medium", "tr": "3 orta boy"}}, {"grams": 120, "id": "green_pepper", "name": {"en": "Green peppers", "tr": "Yeşil biber"}, "note": {"en": "4 long green peppers", "tr": "4 sivri biber"}}, {"grams": 10, "id": "olive_oil", "name": {"en": "Olive oil", "tr": "Zeytinyağı"}, "note": {"en": "2 tsp", "tr": "1 tatlı kaşığı"}}], "per_serving": {"carbs_g": 9.3, "fat_g": 14.9, "grams": 315, "kcal": 226, "protein_g": 14.4}, "servings": 2, "translations": {"en": {"name": "Menemen", "steps": ["Slice the peppers into thin rings; peel the tomatoes and dice them.", "Heat the olive oil in a pan and cook the peppers for 3–4 minutes until soft.", "Add the tomatoes and cook over medium heat for 5–6 minutes until most of the juice has gone; season with salt and chilli flakes.", "Crack in the eggs, stir gently a few times and take the pan off the heat while the eggs are still soft.", "Serve hot with whole-wheat bread."], "summary": "Turkish scrambled eggs softly cooked with tomatoes and peppers: quick, filling and high in protein.", "tip": "After training, add a bowl of Greek yogurt for about 10 g more protein."}, "tr": {"name": "Menemen", "steps": ["Biberleri ince halkalar halinde doğra, domatesleri kabuğunu soyup küp küp kes.", "Zeytinyağını tavada ısıt, biberleri 3–4 dakika yumuşayana kadar kavur.", "Domatesleri ekle, suyunu çekene kadar orta ateşte 5–6 dakika pişir; tuz ve pul biberle tatlandır.", "Yumurtaları tavaya kır, birkaç kez yavaşça karıştır ve yumurtalar sulu kıvamdayken ocaktan al.", "Tam buğday ekmeğiyle sıcak servis et."], "summary": "Domates ve biberle yumuşak pişen klasik Türk kahvaltısı; hızlı, doyurucu ve protein dolu.", "tip": "Antrenman sonrası için bir kase süzme yoğurt eklersen protein 10 g kadar artar."}}, "wait": null}'::jsonb)$$,
  '42501', null, 'a normal user cannot add a recipe');
select lives_ok($$update public.recipes set photo_path = 'x.jpg'$$, 'a normal user update is accepted but matches no row');
select is((select count(*)::int from public.recipes where photo_path is not null), 0, 'a normal user cannot update a recipe');
select throws_ok($$insert into public.curated_foods (barcode, name, kcal_100g) values ('8690000000031', 'Hack', 1)$$,
  '42501', null, 'a normal user cannot add a curated food');

select tests.authenticate_as_anon();
select throws_ok($$select count(*) from public.recipes$$, '42501', null, 'anonymous users cannot read recipes');

select tests.authenticate_as(tests.user_b());
select throws_ok($$insert into public.admin_users (user_id) values (tests.user_b())$$, '42501', null,
  'a user cannot make themselves admin');
select is((select count(*)::int from public.admin_audit), 0, 'a normal user cannot read the audit log');

select * from finish();
rollback;

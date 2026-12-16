-- Tape measurements on body_measurements (schema_35).
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

insert into auth.users (id, instance_id, aud, role, email)
values ('00000000-0000-0000-0000-0000000000d5', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'd5@example.test');

select has_column('public', 'body_measurements', 'waist_cm', 'body_measurements.waist_cm exists');
select has_column('public', 'body_measurements', 'left_calf_cm', 'body_measurements.left_calf_cm exists');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d5","role":"authenticated"}', true);

select lives_ok($$
  insert into public.body_measurements (id, user_id, date, weight_kg, waist_cm, right_arm_cm)
  values ('61000000-0000-0000-0000-0000000000d5', '00000000-0000-0000-0000-0000000000d5', current_date, 80, 82.5, 38)
$$, 'a weigh-in with tape measurements is accepted');

select lives_ok($$
  insert into public.body_measurements (id, user_id, date, weight_kg)
  values ('62000000-0000-0000-0000-0000000000d5', '00000000-0000-0000-0000-0000000000d5', current_date, 80)
$$, 'a weigh-in without tape measurements is still accepted');

select throws_ok($$
  update public.body_measurements set chest_cm = 400 where id = '61000000-0000-0000-0000-0000000000d5'
$$, '23514', null, 'a circumference above 250 cm is rejected');

select * from finish();
rollback;

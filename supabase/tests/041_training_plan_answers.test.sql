-- Focus muscles and training weekdays on profiles (schema_39).
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

insert into auth.users (id, instance_id, aud, role, email)
values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e1@example.test'),
       ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'e2@example.test');

select has_column('public', 'profiles', 'focus_muscles', 'profiles.focus_muscles exists');
select has_column('public', 'profiles', 'training_days', 'profiles.training_days exists');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);

select lives_ok($$
  insert into public.profiles (id, user_id, birth_date, height_cm, experience, goal, weekly_frequency, equipment_access)
  values ('71000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000e1', '1995-03-02', 180,
          'none', 'strength', 3, 'full_gym')
$$, 'an app that does not know the columns can still write a profile');

select lives_ok($$
  update public.profiles set focus_muscles = '{glutes,lats}', training_days = '{2,4,7}'
   where user_id = '00000000-0000-0000-0000-0000000000e1'
$$, 'muscles and weekdays are accepted');

select throws_ok($$
  update public.profiles set focus_muscles = '{heart}' where user_id = '00000000-0000-0000-0000-0000000000e1'
$$, '23514', null, 'a muscle that is not in the catalog is rejected');

select throws_ok($$
  update public.profiles set training_days = '{0,8}' where user_id = '00000000-0000-0000-0000-0000000000e1'
$$, '23514', null, 'a weekday outside 1 to 7 is rejected');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e2","role":"authenticated"}', true);
select is_empty($$ select focus_muscles from public.profiles $$, 'nobody else can read them');

select * from finish();
rollback;

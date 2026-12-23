-- Sets held for a time (schema_41).
begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

select tests.create_two_users();
insert into public.exercises (id, category, equipment, level, scoring_type, primary_muscles)
values ('test_plank', 'strength', 'body_only', 'beginner', 'time', '{abdominals}');
insert into public.workouts (id, user_id, started_at, ended_at)
values ('7a000000-0000-0000-0000-000000000001', tests.user_a(), now() - interval '2 hours', now() - interval '1 hour');
insert into public.workout_exercises (id, user_id, workout_id, position, exercise_id)
values ('7a000000-0000-0000-0000-000000000002', tests.user_a(), '7a000000-0000-0000-0000-000000000001', 0, 'test_plank');

select tests.authenticate_as(tests.user_a());
select lives_ok($$insert into public.sets (id, user_id, workout_exercise_id, position, duration_seconds, is_completed) values
  ('7a000000-0000-0000-0000-000000000011', tests.user_a(), '7a000000-0000-0000-0000-000000000002', 0, 45, true),
  ('7a000000-0000-0000-0000-000000000012', tests.user_a(), '7a000000-0000-0000-0000-000000000002', 1, 80, true)$$,
  'a set can be a time');
select throws_ok($$update public.sets set duration_seconds = 0 where id = '7a000000-0000-0000-0000-000000000011'$$,
  '23514', null, 'no time at all is no set');
select throws_ok($$update public.sets set duration_seconds = 3601 where id = '7a000000-0000-0000-0000-000000000011'$$,
  '23514', null, 'an hour is the longest');
select throws_ok($$update public.sets set reps = 5 where id = '7a000000-0000-0000-0000-000000000011'$$,
  '23514', null, 'a time and repetitions exclude each other');
select is(public.coach_exercise_history('test_plank', 8, 'en') -> 'sessions' -> 0 -> 'top_set',
  '{"kg": 0.0, "reps": 0, "seconds": 80}'::jsonb, 'the coach reads the longest hold');
select is(public.coach_exercise_history('test_plank', 8, 'en') -> 'sessions' -> 0 ->> 'volume_kg', '0', 'a hold adds no volume');

select tests.authenticate_as(tests.user_b());
select is((select count(*) from public.sets where duration_seconds is not null), 0::bigint, 'nobody else sees it');
select throws_ok($$insert into public.sets (id, user_id, workout_exercise_id, position, duration_seconds) values
  ('7a000000-0000-0000-0000-000000000013', tests.user_a(), '7a000000-0000-0000-0000-000000000002', 2, 45)$$,
  '42501', null, 'or writes it');

select * from finish();
rollback;

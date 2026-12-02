-- schema_32 · Follow graph: requests, open accounts, blocks, legacy mirroring, and the sharing levels of profile_view.
begin;
select plan(41);

select tests.create_two_users();
select tests.create_user('00000000-0000-0000-0000-0000000000c3', 'c@example.test');
insert into public.exercises (id, level, category, primary_muscles) values ('barbell_bench_press', 'beginner', 'strength', '{chest}');

-- Data for B (owner of the shared sections). Inserted as the superuser, the way sync would have stored it.
insert into public.routines (id, user_id, name, notes) values
  ('60000000-0000-0000-0000-0000000000b1', tests.user_b(), 'Upper Lower', 'private note');
insert into public.routine_days (id, user_id, routine_id, position, name) values
  ('61000000-0000-0000-0000-0000000000b1', tests.user_b(), '60000000-0000-0000-0000-0000000000b1', 0, 'Upper');
insert into public.routine_exercises (id, user_id, routine_day_id, position, exercise_id, target_sets, target_reps_min, target_reps_max) values
  ('62000000-0000-0000-0000-0000000000b1', tests.user_b(), '61000000-0000-0000-0000-0000000000b1', 0, 'barbell_bench_press', 4, 6, 10);
insert into public.workouts (id, user_id, name, started_at, ended_at, notes) values
  ('70000000-0000-0000-0000-0000000000b1', tests.user_b(), 'Upper', '2026-11-10 18:00+00', '2026-11-10 19:00+00', 'secret note');
insert into public.workout_exercises (id, user_id, workout_id, position, exercise_id) values
  ('71000000-0000-0000-0000-0000000000b1', tests.user_b(), '70000000-0000-0000-0000-0000000000b1', 0, 'barbell_bench_press');
insert into public.sets (id, user_id, workout_exercise_id, position, weight_kg, reps, is_completed) values
  ('72000000-0000-0000-0000-0000000000b1', tests.user_b(), '71000000-0000-0000-0000-0000000000b1', 0, 100, 5, true);
insert into public.personal_records (id, user_id, exercise_id, kind, value, date) values
  ('73000000-0000-0000-0000-0000000000b1', tests.user_b(), 'barbell_bench_press', 'weight', 100, '2026-11-10');
insert into public.body_measurements (id, user_id, date, weight_kg) values
  ('74000000-0000-0000-0000-0000000000b1', tests.user_b(), '2026-11-10', 82.5);

select tests.authenticate_as(tests.user_a());
select public.update_my_social_profile('alice', 'Alice', 'hi', '🔥', 'sky', true, true, false, 'off', 'off', 'off', 'off');
select tests.authenticate_as(tests.user_b());
select public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', true, true, false, 'followers', 'followers', 'followers', 'off');
select tests.authenticate_as(tests.user_a());

-- ===== avatars: a mascot id or a photo inside my own storage folder =====
select throws_ok(
  format($q$select public.update_my_social_profile('alice','Alice','hi','🔥','sky',true,true,false,'off','off','off','off',null,%L)$q$, tests.user_b()::text || '/x.jpg'),
  '22023', 'invalid_avatar', 'a photo path outside my own folder is refused');
select is((public.update_my_social_profile('alice','Alice','hi','🔥','sky',true,true,false,'off','off','off','off','pink_bunny',null)).avatar_mascot,
  'pink_bunny', 'a mascot id is stored');
select is((public.update_my_social_profile('alice','Alice','hi','🔥','sky',true,true,false,'off','off','off','off',null, tests.user_a()::text || '/a1.jpg')).avatar_photo,
  tests.user_a()::text || '/a1.jpg', 'a photo in my own folder is stored');

-- ===== follow requests =====
select is(public.follow_user(tests.user_b()), 'requested', 'private account: a follow is a request');
select is((select count(*) from public.list_follows('following')), 0::bigint, 'a pending request is not "following"');
select is(public.follow_user(tests.user_b()), 'requested', 'asking twice is idempotent');
select throws_ok($$select public.follow_user(tests.user_a())$$, '22023', 'invalid_target', 'cannot follow yourself');

-- A has not been accepted yet: header only, sections locked or hidden, no data.
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'activity'), 'locked', 'before approval: shared-with-followers section is locked');
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'body_weight'), 'hidden', 'before approval: an unshared section is hidden');
select is(jsonb_typeof(public.profile_view(tests.user_b()) -> 'activity'), 'null', 'before approval: no activity data leaves the server');
select is(jsonb_typeof(public.profile_view(tests.user_b()) -> 'stats'), 'null', 'before approval: private account shows no stats');
select is((public.profile_view(tests.user_b()) ->> 'i_follow'), 'requested', 'the viewer sees their pending request');

select tests.authenticate_as(tests.user_b());
select is((select count(*) from public.list_follows('requests')), 1::bigint, 'B sees the request');
select is((public.profile_view() ->> 'pending_count')::int, 1, 'own profile counts pending requests');
select is(public.respond_follow_request(tests.user_a(), true), 'accepted', 'B accepts');
select throws_ok($$select public.respond_follow_request(tests.user_a(), true)$$, '22023', 'no_such_request', 'cannot accept twice');

-- ===== after approval =====
select tests.authenticate_as(tests.user_a());
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'activity'), 'visible', 'follower sees activity');
select is(jsonb_array_length(public.profile_view(tests.user_b()) -> 'activity'), 1, 'activity lists the workout');
select is((public.profile_view(tests.user_b()) -> 'activity' -> 0 ->> 'volume_kg')::int, 500, 'volume is weight x reps of completed sets');
select is((public.profile_view(tests.user_b()) -> 'activity' -> 0) ? 'notes', false, 'workout notes never leave');
select is((public.profile_view(tests.user_b()) -> 'programs' -> 0) ? 'notes', false, 'routine notes never leave');
select is((public.profile_view(tests.user_b()) -> 'programs' -> 0 -> 'days' -> 0 -> 'exercises' -> 0 ->> 'sets')::int, 4, 'program carries targets');
select is((public.profile_view(tests.user_b()) -> 'records' -> 0 ->> 'value_kg')::float8, 100::float8, 'record value');
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'body_weight'), 'hidden', 'body weight stays hidden: its level is off');
select is(jsonb_typeof(public.profile_view(tests.user_b()) -> 'body_weight'), 'null', 'hidden body weight sends no data');
select is((select count(*) from public.list_follows('following')), 1::bigint, 'A follows B');
select is((select count(*) from public.list_follows('followers', tests.user_b())), 1::bigint, 'followers list of a followed account is readable');

-- ===== a stranger =====
select tests.authenticate_as(tests.user_b());
select public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', true, true, false, 'followers', 'followers', 'followers', 'followers');
select tests.authenticate_as('00000000-0000-0000-0000-0000000000c3');
select public.update_my_social_profile('carol', 'Carol', '', '💪', 'ember', true, false, false, 'everyone', 'off', 'off', 'off');
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'body_weight'), 'locked', 'stranger: private account section is locked');
select is(jsonb_typeof(public.profile_view(tests.user_b()) -> 'body_weight'), 'null', 'stranger gets no body weight');
select is((select count(*) from public.list_follows('followers', tests.user_b())), 0::bigint, 'followers of a private account are hidden from strangers');

-- ===== open account follows at once, and can be seen by everyone at the "everyone" level =====
select tests.authenticate_as(tests.user_b());
select is((public.profile_view('00000000-0000-0000-0000-0000000000c3') -> 'sections' ->> 'activity'), 'visible', 'open account, level everyone: visible to a non-follower');
select is(public.follow_user('00000000-0000-0000-0000-0000000000c3'), 'following', 'open account: follow is immediate');

-- A private account stays locked to strangers even at the "everyone" level.
select tests.authenticate_as(tests.user_b());
select public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', true, true, false, 'everyone', 'off', 'off', 'off');
select tests.authenticate_as('00000000-0000-0000-0000-0000000000c3');
select is((public.profile_view(tests.user_b()) -> 'sections' ->> 'activity'), 'locked', 'private account at level everyone: still locked for a stranger');

-- ===== blocks and unfollow =====
select tests.authenticate_as(tests.user_a());
select public.block_user(tests.user_b());
select is((select count(*) from public.follows where follower_id = tests.user_a() or followee_id = tests.user_a()), 0::bigint, 'a block removes every edge');
select is(public.profile_view(tests.user_b()), null, 'a blocked profile does not load');

select tests.authenticate_as_anon();
select throws_ok($$select public.profile_view(null)$$, '42501', null, 'anon cannot read profiles');

-- ===== avatar photos: private bucket, read only by the owner and by people who may see the profile =====
select tests.clear_authentication();
insert into storage.objects (bucket_id, name) values
  ('avatars', tests.user_a()::text || '/a1.jpg'),
  ('avatars', tests.user_a()::text || '/orphan.jpg');
create function pg_temp.visible_photos() returns bigint language plpgsql as $f$
begin
  return (select count(*) from storage.objects where bucket_id = 'avatars');
exception when insufficient_privilege then
  return 0;
end
$f$;
select is((select public from storage.buckets where id = 'avatars'), false, 'the avatars bucket is private');
select tests.authenticate_as(tests.user_a());
select is(pg_temp.visible_photos(), 2::bigint, 'the owner sees both of their own objects');
select tests.authenticate_as('00000000-0000-0000-0000-0000000000c3');
select is((select array_agg(name) from storage.objects where bucket_id = 'avatars'), array[tests.user_a()::text || '/a1.jpg'],
  'a stranger sees the photo the discoverable profile points at, not an unreferenced object');
select tests.authenticate_as(tests.user_b());
select is(pg_temp.visible_photos(), 0::bigint, 'a person who is blocked sees no photo');
select tests.authenticate_as_anon();
select is(pg_temp.visible_photos(), 0::bigint, 'anon sees no photo');

select finish();
rollback;

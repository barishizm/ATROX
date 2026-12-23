-- schema_36 · Privacy hardening: own-row profile reads, avatars through the definer helper, silent blocks,
-- workout counts that follow the activity setting.
begin;
select plan(15);

select tests.create_two_users();

-- A: open and discoverable, activity off, a photo avatar. B: hidden.
select tests.authenticate_as(tests.user_a());
select (public.update_my_social_profile('alice', 'Alice', '', '💪', 'ember', true, false, false, 'off', 'off', 'off', 'off',
  null, tests.user_a()::text || '/a1.jpg')).username;
select tests.authenticate_as(tests.user_b());
select (public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', false, true, false, 'off', 'off', 'off', 'off',
  null, null)).username;
select tests.clear_authentication();
-- Two finished workouts this week, one still running, one from long ago: only the first two count (schema_38).
-- The sets told in the first questions are no workout either.
insert into public.workouts (id, user_id, started_at, ended_at, source) values (gen_random_uuid(), tests.user_a(), now(), now(), 'onboarding');
insert into public.workouts (id, user_id, started_at, ended_at) values
  (gen_random_uuid(), tests.user_a(), now(), now()),
  (gen_random_uuid(), tests.user_a(), now(), now()),
  (gen_random_uuid(), tests.user_a(), now(), null),
  (gen_random_uuid(), tests.user_a(), now() - interval '30 days', now() - interval '30 days');
insert into storage.objects (bucket_id, name) values ('avatars', tests.user_a()::text || '/a1.jpg');

-- ===== profile rows: own row only =====
select tests.authenticate_as(tests.user_b());
select is((select count(*) from public.public_profiles where user_id = tests.user_a()), 0::bigint,
  'another person''s row is not readable, even when discoverable');
select is((select count(*) from public.public_profiles where user_id = tests.user_b()), 1::bigint, 'the own row is readable');

-- ===== the RPCs and the avatar still answer =====
select is((select count(*) from public.search_people('ali')), 1::bigint, 'search still finds the discoverable person');
select isnt(public.profile_view(tests.user_a(), 'en'), null, 'the profile still loads');
select is((select count(*) from storage.objects where bucket_id = 'avatars'), 1::bigint,
  'the avatar of a visible profile is readable');

-- ===== workout counts follow the activity setting =====
select is(public.profile_view(tests.user_a(), 'en') -> 'stats' ->> 'weekly_workouts', '0',
  'weekly workouts are withheld while activity is off');
select tests.authenticate_as(tests.user_a());
select (public.update_my_social_profile('alice', 'Alice', '', '💪', 'ember', true, false, false, 'everyone', 'off', 'off', 'off',
  null, tests.user_a()::text || '/a1.jpg')).username;
select tests.authenticate_as(tests.user_b());
select is(public.profile_view(tests.user_a(), 'en') -> 'stats' ->> 'weekly_workouts', '2',
  'weekly workouts show once activity is shared');

-- ===== blocks stay silent for the blocked side =====
select tests.authenticate_as(tests.user_a());
select public.block_user(tests.user_b());
select throws_ok($$select public.follow_user(tests.user_b())$$, '42501', 'blocked', 'the blocker is told about their own block');
select tests.authenticate_as(tests.user_b());
select throws_ok($$select public.follow_user(tests.user_a())$$, '22023', 'profile_required',
  'the blocked side sees what a missing profile looks like');
select is((select count(*) from storage.objects where bucket_id = 'avatars'), 0::bigint, 'the blocked side sees no avatar');
select throws_ok($$select public.social_blocked_by(tests.user_a(), tests.user_b())$$, '42501', null,
  'clients cannot ask who blocked whom');

-- ===== a block belongs to the person who made it (schema_38) =====
select public.block_user(tests.user_a());
select public.unblock_user(tests.user_a());
select tests.clear_authentication();
select is((select count(*) from public.friendships where status = 'blocked' and requester_id = tests.user_a()), 1::bigint,
  'blocking back and unblocking does not remove the other side''s block');
select tests.authenticate_as(tests.user_b());
select public.delete_my_profile();
select tests.clear_authentication();
select is((select count(*) from public.friendships where status = 'blocked' and requester_id = tests.user_a()), 1::bigint,
  'turning social off does not remove a block somebody else made');
select tests.authenticate_as(tests.user_a());
select public.unblock_user(tests.user_b());
select tests.clear_authentication();
select is((select count(*) from public.friendships), 0::bigint, 'the blocker can still remove it');
select tests.authenticate_as(tests.user_a());
select throws_ok($$select public.social_weekly_workouts(tests.user_b())$$, '42501', null, 'clients cannot count somebody''s workouts');

select * from finish();
rollback;

-- schema_37 · Legacy friend RPCs are closed to clients; coach_limits is read by signed-in users only.
begin;
select plan(14);

select tests.create_two_users();
-- list_social joins the other person's profile, so the blocked user needs one.
select tests.authenticate_as(tests.user_b());
do $$ begin perform public.update_my_social_profile('bob', 'Bob', '', '🔥', 'sky', true, false, true, 'off', 'off', 'off', 'off'); end $$;

-- ===== legacy friend RPCs: no client can call them =====
select tests.authenticate_as(tests.user_a());
select throws_ok($$select public.send_request(tests.user_b())$$, '42501', null, 'send_request is closed');
select throws_ok($$select public.respond_request(tests.user_b(), true)$$, '42501', null, 'respond_request is closed');
select throws_ok($$select public.remove_friend(tests.user_b())$$, '42501', null, 'remove_friend is closed');
select throws_ok($$select * from public.search_users('alice')$$, '42501', null, 'search_users is closed');
select throws_ok($$select * from public.resolve_invite('alice')$$, '42501', null, 'resolve_invite is closed');
select throws_ok($$select * from public.friends_leaderboard('score')$$, '42501', null, 'friends_leaderboard is closed');
select throws_ok($$select public.upsert_my_profile('alice', 'Alice', '🔥', 'sky', true, true)$$, '42501', null,
  'upsert_my_profile is closed');

-- What the current app calls keeps working, blocks included (they still live in friendships).
select is((public.update_my_social_profile('alice', 'Alice', '', '🔥', 'sky', true, false, true, 'off', 'off', 'off', 'off')).username,
  'alice', 'update_my_social_profile still works');
select lives_ok($$select public.block_user(tests.user_b())$$, 'block_user still works');
select is((select count(*) from public.list_social() where relation = 'blocked'), 1::bigint, 'list_social still reports my blocks');

-- ===== coach_limits =====
select is((select count(*) from public.coach_limits), 2::bigint, 'a signed-in user reads both tiers');
select throws_ok($$update public.coach_limits set daily_messages = 999$$, '42501', null, 'a signed-in user cannot change limits');
select tests.authenticate_as_anon();
select throws_ok($$select * from public.coach_limits$$, '42501', null, 'anon cannot read coach_limits');
select throws_ok($$delete from public.coach_limits$$, '42501', null, 'anon cannot delete coach_limits');

select finish();
rollback;

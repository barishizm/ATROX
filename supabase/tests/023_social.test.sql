-- P085 · Social layer: username policy, visibility (discoverable / follows / blocks), request flow, impersonation.
-- Uses the follow-graph RPCs the app calls today; the legacy friend RPCs are closed to clients (schema_37, 040).
begin;
select plan(32);

select tests.create_two_users();
select tests.create_user('00000000-0000-0000-0000-0000000000c3', 'c@example.test');

-- ===== username and text policy =====
select ok(public.social_username_ok('iron_mike'), 'username: plain handle ok');
select ok(not public.social_username_ok('ab'), 'username: too short');
select ok(not public.social_username_ok('Upper'), 'username: uppercase rejected (stored lowercase)');
select ok(not public.social_username_ok('admin'), 'username: reserved word rejected');
select ok(not public.social_username_ok('f_u_c_k'), 'username: separators do not hide a blocked word');
select ok(not public.social_text_ok('SİKTİR'), 'text: Turkish blocklist applies to normalised text');
select ok(public.social_text_ok('Ayşe Yılmaz'), 'text: ordinary Turkish name passes');

-- ===== profiles =====
select tests.authenticate_as(tests.user_a());
select is((public.update_my_social_profile('alice', 'Alice', '', '🔥', 'sky', true, true, true, 'off', 'off', 'off', 'off')).username,
  'alice', 'A creates a profile');
select tests.authenticate_as(tests.user_b());
select throws_ok($$select public.update_my_social_profile('Alice', 'Bob', '', '💪', 'ember', true, true, false, 'off', 'off', 'off', 'off')$$,
  '23505', 'username_taken',
  'username is unique case-insensitively');
select is((public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', false, true, false, 'off', 'off', 'off', 'off')).is_discoverable,
  false, 'B creates a hidden profile');
select is(public.username_available('alice'), false, 'username_available: taken');
select is(public.username_available('bobby'), true, 'username_available: free');

-- ===== visibility =====
select tests.authenticate_as(tests.user_a());
select is((select count(*) from public.public_profiles where user_id = tests.user_b()), 0::bigint,
  'A cannot read B: not discoverable, not followed');
select tests.authenticate_as(tests.user_b());
select is((select count(*) from public.public_profiles where user_id = tests.user_a()), 0::bigint,
  'B cannot read A''s row directly even when A is discoverable: other profiles come only through the RPCs (schema_36)');
select is((select count(*) from public.search_people('ali')), 1::bigint, 'search finds a discoverable user by prefix');
select is((select count(*) from public.search_people('lice')), 0::bigint, 'search is prefix based, not substring');
select is((select count(*) from public.search_people('a')), 0::bigint, 'search needs at least two characters');

-- ===== requests =====
select is(public.follow_user(tests.user_a()), 'requested', 'B asks to follow A (a private account)');
select tests.authenticate_as(tests.user_a());
select is((select count(*) from public.list_follows('requests')), 1::bigint, 'A sees the incoming request');
select is(public.respond_follow_request(tests.user_b(), true), 'accepted', 'A accepts');
select is((select count(*) from public.public_profiles where user_id = tests.user_a()), 1::bigint,
  'the own row stays readable');

-- ===== score visibility =====
select tests.clear_authentication();
select public.social_publish(tests.user_a(), 61, false, 3);
select tests.authenticate_as(tests.user_b());
select is((select value from public.follow_leaderboard('score') where username = 'alice'), 61, 'a follower sees the shared score');
select tests.authenticate_as(tests.user_a());
select is((select (public.update_my_social_profile('alice', 'Alice', '', '🔥', 'sky', true, true, false, 'off', 'off', 'off', 'off')).shared_overall_score), null,
  'turning sharing off withdraws the published score');
select tests.authenticate_as(tests.user_b());
select is((select value from public.follow_leaderboard('score') where username = 'alice'), null,
  'the follower no longer sees the score');

-- ===== blocking cuts both ways =====
select public.block_user(tests.user_a());
select is((select count(*) from public.public_profiles where user_id = tests.user_a()), 0::bigint, 'blocker cannot read the blocked profile');
select is((select count(*) from public.search_people('ali')), 0::bigint, 'blocked user is not in search results');
select tests.authenticate_as(tests.user_a());
select is((select count(*) from public.public_profiles where user_id = tests.user_b()), 0::bigint, 'blocked side cannot read the blocker either');
select is((select count(*) from public.list_social()), 0::bigint, 'blocked side sees nothing about the block');
select throws_ok($$select public.follow_user(tests.user_b())$$, '22023', 'profile_required',
  'blocked side cannot follow and is not told about the block (schema_36)');

-- ===== impersonation / anon =====
select throws_ok($$insert into public.friendships (requester_id, addressee_id) values (tests.user_a(), tests.user_b())$$, '42501', null,
  'clients cannot insert friendships directly');
select tests.authenticate_as_anon();
select throws_ok($$select * from public.list_social()$$, '42501', null, 'anon cannot call social functions');
select tests.clear_authentication();
select throws_ok($$select public.follow_user(tests.user_b())$$, '28000', 'not_authenticated', 'no JWT, no social');
select finish();
rollback;

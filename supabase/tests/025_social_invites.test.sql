-- P088 · Invite links resolve through resolve_person: exact username, works for hidden profiles, respects blocks,
-- needs a profile of your own. (resolve_invite, the friend-era version, is closed to clients since schema_37.)
begin;
select plan(6);

select tests.create_two_users();
select tests.authenticate_as(tests.user_a());
select public.update_my_social_profile('alice', 'Alice', '', '🔥', 'sky', false, true, false, 'off', 'off', 'off', 'off');
select tests.authenticate_as(tests.user_b());
select public.update_my_social_profile('bob', 'Bob', '', '💪', 'ember', false, true, false, 'off', 'off', 'off', 'off');

select is((select count(*) from public.search_people('alice')), 0::bigint, 'a hidden profile is not in search');
select is((select username from public.resolve_person('Alice ')), 'alice', 'the invite link still resolves it (case and spaces ignored)');
select is((select i_follow from public.resolve_person('alice')), 'none', 'the follow relation is reported');
select is((select count(*) from public.resolve_person('bob')), 0::bigint, 'your own link resolves to nobody');
select public.block_user(tests.user_a());
select is((select count(*) from public.resolve_person('alice')), 0::bigint, 'a blocked person does not resolve');
select tests.authenticate_as_anon();
select throws_ok($$select * from public.resolve_person('alice')$$, '42501', null, 'anon cannot resolve invites');

select finish();
rollback;

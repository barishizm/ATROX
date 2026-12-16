-- schema_37 · Close the last client surface the 2026-12-16 audit left open.
--
-- 1. Legacy friend RPCs. The app moved to the follow graph (schema_32) on 2026-12-02; the current client calls none of
--    these, and the only callers were TestFlight builds from before that date. EXECUTE is revoked from clients; the
--    functions stay so a grant can bring one back. The friendships table still holds blocks (block_user / unblock_user /
--    list_social), so those three are untouched.
-- 2. coach_limits holds the per-tier quota numbers. The app reads it only while signed in (ServerCoachQuotaLoader), and
--    the Edge Functions read it with the service role, so anonymous reads are dropped.

-- ---------------------------------------------------------------- 1. legacy friend RPCs
revoke execute on function public.send_request(uuid)              from public, anon, authenticated;
revoke execute on function public.respond_request(uuid, boolean)  from public, anon, authenticated;
revoke execute on function public.remove_friend(uuid)             from public, anon, authenticated;
revoke execute on function public.search_users(text)              from public, anon, authenticated;
revoke execute on function public.resolve_invite(text)            from public, anon, authenticated;
revoke execute on function public.friends_leaderboard(text)       from public, anon, authenticated;
revoke execute on function public.upsert_my_profile(text, text, text, text, boolean, boolean)
                                                                  from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. coach_limits: signed-in readers only
drop policy coach_limits_select_all on public.coach_limits;
revoke select on public.coach_limits from anon;
create policy coach_limits_select_signed_in on public.coach_limits
  for select to authenticated using (true);

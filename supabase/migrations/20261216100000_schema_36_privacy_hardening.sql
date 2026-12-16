-- schema_36 · Privacy hardening after the 2026-12-16 database audit (Supabase security advisor + manual review).
--
-- 1. public_profiles: a signed-in user could read whole rows of every discoverable profile straight from REST
--    (weekly workouts of private accounts, sharing flags, timestamps, the full directory). Clients have only ever read
--    their own row; everyone else's profile comes through the RPCs, which apply blocks, privacy and sharing levels.
--    The select policy is now own-row only.
-- 2. Avatars: the avatar read policy asked public_profiles as the caller; it now asks private.avatar_visible(), a
--    definer helper with the same answer the old profile visibility gave (own, or not blocked and discoverable / friend
--    / follow either way). The private schema is not exposed through the API.
-- 3. social_is_blocked / social_are_friends / social_follows were callable through /rpc. They answer only for the caller,
--    but "is X blocking me?" was still answerable. No policy calls them any more, so clients lose EXECUTE; the definer
--    RPCs that use them run as the owner and are unaffected.
-- 4. follow_user / send_request told the blocked person "blocked". Now the blocked side gets profile_required, the same
--    as a missing profile; only the blocker hears "blocked".
-- 5. Workout counts follow the activity setting: profile_view stats (0 when activity is not visible), the weekly
--    leaderboards and list_social (null unless the person shares activity).
-- 6. Billing tables get explicit no-access policies (they already had RLS and no client grants).
--
-- Accepted and left as they are (documented in docs/02-MIMARI.md): the remaining "security definer executable by
-- authenticated" advisor warnings are the app's RPCs, each scoped to auth.uid() with search_path = '' and no anon EXECUTE;
-- the legacy friend RPCs stay for older builds; coach_limits stays a public reference table (tier limits, no personal
-- data). Leaked-password protection is an Auth setting, not SQL.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- ---------------------------------------------------------------- 1. own-row profile reads
drop policy public_profiles_select on public.public_profiles;
create policy public_profiles_select_own on public.public_profiles for select to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------- 2. avatars
create function private.avatar_visible(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.public_profiles p
     where p.avatar_photo = p_name
       and (p.user_id = (select auth.uid())
            or (not public.social_is_blocked((select auth.uid()), p.user_id)
                and (p.is_discoverable
                     or public.social_are_friends((select auth.uid()), p.user_id)
                     or public.social_follows((select auth.uid()), p.user_id)
                     or public.social_follows(p.user_id, (select auth.uid()))))))
$$;
revoke all on function private.avatar_visible(text) from public, anon;
grant execute on function private.avatar_visible(text) to authenticated;

drop policy avatars_select_visible on storage.objects;
create policy avatars_select_visible on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or private.avatar_visible(name))
  );

-- ---------------------------------------------------------------- 3. helpers off the API
revoke execute on function public.social_is_blocked(uuid, uuid), public.social_are_friends(uuid, uuid),
  public.social_follows(uuid, uuid) from authenticated;

-- Did p_blocker block p_blocked? Internal only (called from definer RPCs).
create function public.social_blocked_by(p_blocker uuid, p_blocked uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.friendships f
                  where f.status = 'blocked' and f.requester_id = p_blocker and f.addressee_id = p_blocked)
$$;
revoke all on function public.social_blocked_by(uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------- 4. blocks stay silent
create or replace function public.follow_user(p_target uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_me uuid := public.social_uid(); v_private boolean; v_status text;
begin
  perform public.social_hit(v_me, 'follow', 60, interval '1 hour');
  if p_target = v_me then raise exception 'invalid_target' using errcode = '22023'; end if;
  if not exists (select 1 from public.public_profiles where user_id = v_me) then
    raise exception 'profile_required' using errcode = '22023';
  end if;
  select p.is_private into v_private from public.public_profiles p where p.user_id = p_target;
  if not found then raise exception 'profile_required' using errcode = '22023'; end if;
  -- My own block is mine to know; theirs looks exactly like a missing profile.
  if public.social_blocked_by(p_target, v_me) then raise exception 'profile_required' using errcode = '22023'; end if;
  if public.social_blocked_by(v_me, p_target) then raise exception 'blocked' using errcode = '42501'; end if;

  select f.status into v_status from public.follows f where f.follower_id = v_me and f.followee_id = p_target;
  if found then return case v_status when 'accepted' then 'following' else 'requested' end; end if;

  insert into public.follows (follower_id, followee_id, status, responded_at)
  values (v_me, p_target, case when v_private then 'pending' else 'accepted' end,
          case when v_private then null else now() end);
  return case when v_private then 'requested' else 'following' end;
end
$function$;

create or replace function public.send_request(p_addressee uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_me uuid := public.social_uid(); v_f public.friendships;
begin
  perform public.social_hit(v_me, 'request', 30, interval '1 hour');
  if p_addressee = v_me then raise exception 'invalid_target' using errcode = '22023'; end if;
  if not exists (select 1 from public.public_profiles where user_id = v_me)
     or not exists (select 1 from public.public_profiles where user_id = p_addressee) then
    raise exception 'profile_required' using errcode = '22023';
  end if;
  if public.social_blocked_by(p_addressee, v_me) then raise exception 'profile_required' using errcode = '22023'; end if;
  if public.social_blocked_by(v_me, p_addressee) then raise exception 'blocked' using errcode = '42501'; end if;

  select * into v_f from public.friendships f
   where least(f.requester_id, f.addressee_id) = least(v_me, p_addressee)
     and greatest(f.requester_id, f.addressee_id) = greatest(v_me, p_addressee);
  if found then
    if v_f.status = 'accepted' then return 'friend'; end if;
    if v_f.requester_id = v_me then return 'outgoing'; end if;
    -- they already asked me: sending a request back accepts theirs
    update public.friendships set status = 'accepted', responded_at = now() where id = v_f.id;
    return 'friend';
  end if;
  insert into public.friendships (requester_id, addressee_id) values (v_me, p_addressee);
  return 'outgoing';
end
$function$;

-- ---------------------------------------------------------------- 5. workout counts follow the activity setting
create or replace function public.profile_view(p_user uuid DEFAULT NULL::uuid, p_locale text DEFAULT 'en'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me     uuid := public.social_uid();
  v_owner  uuid := coalesce(p_user, v_me);
  v_self   boolean := coalesce(p_user, v_me) = v_me;
  v_p      public.public_profiles;
  v_loc    text := case when lower(left(coalesce(p_locale, 'en'), 2)) = 'tr' then 'tr' else 'en' end;
  v_member boolean;
  v_open   boolean;
  v_i_follow text := 'none';
  v_follows_me boolean := false;
  v_stats  jsonb := null;
  v_out    jsonb;
  v_state  jsonb := '{}'::jsonb;
  v_activity jsonb := null;
  v_programs jsonb := null;
  v_records  jsonb := null;
  v_weight   jsonb := null;
begin
  perform public.social_hit(v_me, 'profile_view', 120, interval '1 minute');
  select * into v_p from public.public_profiles p where p.user_id = v_owner;
  if not found then return null; end if;
  if not v_self and public.social_is_blocked(v_me, v_owner) then return null; end if;
  -- Anyone with a profile of their own may open a profile by link or from a list; nobody else may.
  if not v_self and not exists (select 1 from public.public_profiles where user_id = v_me) then return null; end if;

  if not v_self then
    select case f.status when 'accepted' then 'following' else 'requested' end into v_i_follow
      from public.follows f where f.follower_id = v_me and f.followee_id = v_owner;
    v_i_follow := coalesce(v_i_follow, 'none');
    v_follows_me := exists (select 1 from public.follows f
                             where f.follower_id = v_owner and f.followee_id = v_me and f.status = 'accepted');
  end if;
  v_member := v_self or v_i_follow = 'following';
  v_open := not v_p.is_private;

  -- Sections: state is visible | locked | hidden.
  v_state := jsonb_build_object(
    'activity',    case when v_self or (v_p.share_activity <> 'off' and (v_member or (v_open and v_p.share_activity = 'everyone'))) then 'visible'
                        when v_p.share_activity = 'off' then 'hidden' else 'locked' end,
    'programs',    case when v_self or (v_p.share_programs <> 'off' and (v_member or (v_open and v_p.share_programs = 'everyone'))) then 'visible'
                        when v_p.share_programs = 'off' then 'hidden' else 'locked' end,
    'records',     case when v_self or (v_p.share_records <> 'off' and (v_member or (v_open and v_p.share_records = 'everyone'))) then 'visible'
                        when v_p.share_records = 'off' then 'hidden' else 'locked' end,
    'body_weight', case when v_self or (v_p.share_body_weight <> 'off' and (v_member or (v_open and v_p.share_body_weight = 'everyone'))) then 'visible'
                        when v_p.share_body_weight = 'off' then 'hidden' else 'locked' end);

  if v_self or v_member or v_open then
    -- Workout counts are activity: they follow the activity setting like the workout list does. The keys stay (as 0)
    -- because shipped clients decode them as plain integers; clients draw them only when activity is visible.
    v_stats := jsonb_build_object(
      'weekly_workouts', case when v_state ->> 'activity' = 'visible' then v_p.weekly_workouts else 0 end,
      'score', case when v_self or v_p.share_score then v_p.shared_overall_score end,
      'score_provisional', case when v_self or v_p.share_score then v_p.shared_score_provisional else false end,
      'workouts_total', case when v_state ->> 'activity' = 'visible' then (select count(*) from public.workouts w
                          where w.user_id = v_owner and w.deleted_at is null and w.ended_at is not null) else 0 end);
  end if;

  if v_state ->> 'activity' = 'visible' then
    select coalesce(jsonb_agg(a order by a.started_at desc), '[]'::jsonb) into v_activity
    from (
      select w.id, coalesce(nullif(btrim(w.name), ''), '') as name, w.started_at,
             extract(epoch from (w.ended_at - w.started_at))::integer as duration_seconds,
             (select count(*) from public.workout_exercises we where we.workout_id = w.id and we.deleted_at is null) as exercise_count,
             (select count(*) from public.sets s join public.workout_exercises we on we.id = s.workout_exercise_id
               where we.workout_id = w.id and s.deleted_at is null and s.is_completed and s.set_type <> 'warmup') as set_count,
             coalesce((select round(sum(s.weight_kg * s.reps))::integer from public.sets s
                         join public.workout_exercises we on we.id = s.workout_exercise_id
                        where we.workout_id = w.id and s.deleted_at is null and s.is_completed and s.set_type <> 'warmup'), 0) as volume_kg
        from public.workouts w
       where w.user_id = v_owner and w.deleted_at is null and w.ended_at is not null
       order by w.started_at desc
       limit 10
    ) a;
  end if;

  if v_state ->> 'programs' = 'visible' then
    select coalesce(jsonb_agg(r order by r.updated_at desc), '[]'::jsonb) into v_programs
    from (
      select rt.id, rt.name, rt.updated_at,
             coalesce((
               select jsonb_agg(jsonb_build_object(
                        'id', d.id, 'name', d.name,
                        'exercises', coalesce((
                          select jsonb_agg(jsonb_build_object(
                                   'name', coalesce(t.name, ce.name, ''),
                                   'sets', re.target_sets, 'reps_min', re.target_reps_min, 'reps_max', re.target_reps_max)
                                 order by re.position)
                            from public.routine_exercises re
                            left join lateral (
                              select et.name from public.exercise_translations et
                               where et.exercise_id = re.exercise_id and et.locale in (v_loc, 'en')
                               order by (et.locale = v_loc) desc limit 1) t on true
                            left join public.custom_exercises ce on ce.id = re.custom_exercise_id and ce.user_id = re.user_id
                           where re.routine_day_id = d.id and re.deleted_at is null), '[]'::jsonb))
                      order by d.position)
                 from public.routine_days d where d.routine_id = rt.id and d.deleted_at is null), '[]'::jsonb) as days
        from public.routines rt
       where rt.user_id = v_owner and rt.deleted_at is null
       order by rt.updated_at desc
       limit 8
    ) r;
  end if;

  if v_state ->> 'records' = 'visible' then
    select coalesce(jsonb_agg(x order by x.date desc), '[]'::jsonb) into v_records
    from (
      select * from (
        select distinct on (pr.exercise_id, pr.custom_exercise_id, pr.kind)
               coalesce(t.name, ce.name, '') as exercise, pr.kind, pr.value::float8 as value_kg, pr.date
          from public.personal_records pr
          left join lateral (
            select et.name from public.exercise_translations et
             where et.exercise_id = pr.exercise_id and et.locale in (v_loc, 'en')
             order by (et.locale = v_loc) desc limit 1) t on true
          left join public.custom_exercises ce on ce.id = pr.custom_exercise_id and ce.user_id = pr.user_id
         where pr.user_id = v_owner and pr.deleted_at is null and pr.kind in ('weight', 'e1rm')
         order by pr.exercise_id, pr.custom_exercise_id, pr.kind, pr.value desc
      ) best
      order by best.date desc
      limit 12
    ) x;
  end if;

  if v_state ->> 'body_weight' = 'visible' then
    select jsonb_build_object(
             'latest_kg', (select m.weight_kg::float8 from public.body_measurements m
                            where m.user_id = v_owner and m.deleted_at is null order by m.date desc limit 1),
             'latest_date', (select m.date from public.body_measurements m
                              where m.user_id = v_owner and m.deleted_at is null order by m.date desc limit 1),
             'series', coalesce((
               select jsonb_agg(jsonb_build_object('date', s.date, 'kg', s.weight_kg::float8) order by s.date)
                 from (select m.date, m.weight_kg from public.body_measurements m
                        where m.user_id = v_owner and m.deleted_at is null order by m.date desc limit 30) s), '[]'::jsonb))
      into v_weight;
  end if;

  v_out := jsonb_build_object(
    'user_id', v_p.user_id, 'username', v_p.username, 'display_name', v_p.display_name, 'bio', v_p.bio,
    'avatar_emoji', v_p.avatar_emoji, 'avatar_color', v_p.avatar_color,
    'avatar_mascot', v_p.avatar_mascot, 'avatar_photo', v_p.avatar_photo, 'is_private', v_p.is_private,
    'is_me', v_self, 'i_follow', v_i_follow, 'follows_me', v_follows_me,
    'followers_count', (select count(*) from public.follows f where f.followee_id = v_owner and f.status = 'accepted'),
    'following_count', (select count(*) from public.follows f where f.follower_id = v_owner and f.status = 'accepted'),
    'pending_count', case when v_self then (select count(*) from public.follows f where f.followee_id = v_owner and f.status = 'pending') end,
    'joined_at', v_p.created_at,
    'sections', v_state, 'stats', v_stats,
    'activity', v_activity, 'programs', v_programs, 'records', v_records, 'body_weight', v_weight);
  return v_out;
end
$function$;

create or replace function public.follow_leaderboard(p_period text)
 RETURNS SETOF follow_ranking_row
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_me uuid := public.social_uid();
begin
  if p_period not in ('score', 'weekly', 'month') then raise exception 'invalid_period' using errcode = '22023'; end if;
  return query
    with members as (
      select p.*
      from public.public_profiles p
      where p.user_id = v_me
         or (public.social_follows(v_me, p.user_id) and not public.social_is_blocked(v_me, p.user_id))
    ), valued as (
      select m.*,
             case p_period
               when 'score' then case when m.share_score or m.user_id = v_me then m.shared_overall_score end
               when 'weekly' then case when m.user_id = v_me or m.share_activity <> 'off' then m.weekly_workouts end
               else case when m.share_score and m.shared_overall_score is not null then
                      m.shared_overall_score - coalesce((
                        select h.score from public.social_score_history h
                         where h.user_id = m.user_id and h.day >= date_trunc('month', now() at time zone 'utc')::date
                         order by h.day limit 1), m.shared_overall_score)
                    end end as v
      from members m
    )
    select (rank() over (order by v desc nulls last))::integer,
           v.user_id, v.username, v.display_name, v.avatar_emoji, v.avatar_color, v.avatar_mascot, v.avatar_photo,
           v.v, case when p_period = 'score' then v.shared_score_provisional else false end, v.user_id = v_me
    from valued v
    order by 1, v.username;
end
$function$;

create or replace function public.friends_leaderboard(p_period text)
 RETURNS SETOF social_ranking_row
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_me uuid := public.social_uid();
begin
  if p_period not in ('score', 'weekly', 'month') then raise exception 'invalid_period' using errcode = '22023'; end if;
  return query
    with members as (
      select p.*
      from public.public_profiles p
      where p.user_id = v_me
         or (public.social_are_friends(v_me, p.user_id) and not public.social_is_blocked(v_me, p.user_id))
    ), valued as (
      select m.*,
             case p_period
               when 'score' then case when m.share_score or m.user_id = v_me then m.shared_overall_score end
               when 'weekly' then case when m.user_id = v_me or m.share_activity <> 'off' then m.weekly_workouts end
               else case when m.share_score and m.shared_overall_score is not null then
                      m.shared_overall_score - coalesce((
                        select h.score from public.social_score_history h
                         where h.user_id = m.user_id and h.day >= date_trunc('month', now() at time zone 'utc')::date
                         order by h.day limit 1), m.shared_overall_score)
                    end end as v
      from members m
    )
    -- Equal values share a rank (rank(), not row_number()); names only order the ties for display.
    select (rank() over (order by v desc nulls last))::integer,
           v.user_id, v.username, v.display_name, v.avatar_emoji, v.avatar_color,
           v.v, case when p_period = 'score' then v.shared_score_provisional else false end, v.user_id = v_me
    from valued v
    order by 1, v.username;
end
$function$;

create or replace function public.list_social()
 RETURNS SETOF social_person
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_me uuid := public.social_uid();
begin
  return query
    select p.user_id, p.username, p.display_name, p.avatar_emoji, p.avatar_color,
           case when f.status = 'accepted' then 'friend'
                when f.status = 'blocked' then 'blocked'
                when f.requester_id = v_me then 'outgoing' else 'incoming' end,
           case when f.status = 'accepted' and p.share_score then p.shared_overall_score end,
           case when f.status = 'accepted' and p.share_score then p.shared_score_provisional else false end,
           case when f.status = 'accepted' and p.share_activity <> 'off' then p.weekly_workouts end
    from public.friendships f
    join public.public_profiles p
      on p.user_id = case when f.requester_id = v_me then f.addressee_id else f.requester_id end
    where (f.requester_id = v_me or f.addressee_id = v_me)
      -- a block hides me from them, never them from me
      and (f.status <> 'blocked' or f.requester_id = v_me)
    order by f.status, p.username;
end
$function$;

-- ---------------------------------------------------------------- 6. billing
create policy app_account_tokens_no_client_access on billing.app_account_tokens for select to authenticated using (false);
create policy app_store_events_no_client_access on billing.app_store_events for select to authenticated using (false);

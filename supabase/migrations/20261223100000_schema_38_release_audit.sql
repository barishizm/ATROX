-- schema_38 · Four fixes found in the release audit (2026-12-23):
--   1. A subscription renewed from a second ATROX account belongs to that account, not to the one that bought it first.
--   2. A restore while Apple still retries the payment does not end the grace period on the server.
--   3. A person who is blocked cannot remove the block by turning social off or by blocking back.
--   4. The shared weekly workout count is counted from the workouts instead of a number that was only sent together
--      with a shared score.
--   5. Weights keep three decimals of a kilogram. With two, 135 lb came back from a restore as 135.01 lb.
--   6. A purchase that was refunded before its account was known cannot be brought back with the old receipt.
-- Not deployed by the run that wrote it; see docs/BLOCKED.md.
-- Rewrites two tables once; give up instead of queueing behind a long transaction, the migration can be run again.
set local lock_timeout = '10s';

-- ================================================================= 1 + 2 · App Store entitlements
create index if not exists app_store_events_refund_idx on billing.app_store_events (original_transaction_id)
  where notification_type in ('REFUND', 'REVOKE');

create or replace function public.appstore_apply(
  p_user uuid, p_token uuid, p_product text, p_status text, p_expires_at timestamptz, p_original_transaction_id text,
  p_environment text, p_will_renew boolean, p_signed_at timestamptz)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_token_user uuid;
  v_row        public.entitlements;
  v_user       uuid;
  v_moves      boolean := false;
  v_rows       integer;
begin
  if p_token is not null then
    select t.user_id into v_token_user from billing.app_account_tokens t where t.token = p_token;
  end if;
  select e.* into v_row from public.entitlements e
   where e.original_transaction_id = p_original_transaction_id and e.environment = p_environment
     for update;

  if p_user is not null and p_token is not null and v_token_user is distinct from p_user then
    return jsonb_build_object('matched', false, 'reason', 'token_mismatch', 'user_id', null, 'applied', false);
  end if;

  -- Apple keeps one original transaction per Apple ID, however many ATROX accounts it is used with. The token inside
  -- the newest period names the account that paid for it. An older period (a refund or a restore of what the first
  -- account once bought) must not take it back.
  if v_row.user_id is not null and v_token_user is not null and v_row.user_id <> v_token_user then
    v_moves := p_status in ('active', 'trial', 'grace_period')
      and (v_row.expires_at is null or p_expires_at is null or p_expires_at > v_row.expires_at);
    if not v_moves then
      if p_user is not null then
        return jsonb_build_object('matched', false, 'reason', 'owned_by_other', 'user_id', null, 'applied', false);
      end if;
      return jsonb_build_object('matched', true, 'reason', null, 'user_id', v_row.user_id, 'applied', false);
    end if;
  end if;

  if p_user is not null then
    if v_row.user_id is not null and v_row.user_id <> p_user and not v_moves then
      return jsonb_build_object('matched', false, 'reason', 'owned_by_other', 'user_id', null, 'applied', false);
    end if;
    v_user := p_user;
    -- The transaction alone looks expired while Apple retries the payment; only a notification knows about the grace
    -- period, and only a notification may end it early.
    if p_status = 'expired' and v_row.status = 'grace_period' and v_row.expires_at > now() then
      return jsonb_build_object('matched', true, 'reason', null, 'user_id', v_user, 'applied', false,
        'kept_status', v_row.status, 'kept_expires_at', v_row.expires_at);
    end if;
    -- Apple told about a refund while nobody was known to own the purchase, so there is no row that says so. The receipt
    -- on the phone is older than that and still looks paid.
    if v_row.user_id is null and exists (
      select 1 from billing.app_store_events ev
       where ev.original_transaction_id = p_original_transaction_id and ev.environment = p_environment
         and ev.notification_type in ('REFUND', 'REVOKE') and ev.signed_at >= p_signed_at
    ) then
      return jsonb_build_object('matched', true, 'reason', null, 'user_id', v_user, 'applied', false,
        'kept_status', 'refunded', 'kept_expires_at', p_expires_at);
    end if;
  else
    v_user := coalesce(v_token_user, v_row.user_id);
    if v_user is null then
      return jsonb_build_object('matched', false,
        'reason', case when p_token is null then 'no_token' else 'unknown_token' end, 'user_id', null, 'applied', false);
    end if;
  end if;

  insert into public.entitlements (user_id, tier, source, product_id, status, expires_at, original_transaction_id,
                                   environment, will_renew, signed_at)
  values (v_user, 'pro', 'app_store', p_product, p_status, p_expires_at, p_original_transaction_id, p_environment,
          p_will_renew, p_signed_at)
  on conflict (original_transaction_id, environment) do update
     set user_id = case when v_moves then excluded.user_id else public.entitlements.user_id end,
         product_id = excluded.product_id, status = excluded.status, expires_at = excluded.expires_at,
         will_renew = excluded.will_renew, signed_at = excluded.signed_at
   where public.entitlements.signed_at is null or excluded.signed_at >= public.entitlements.signed_at;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    -- What is stored is newer than what was sent: the answer is what is stored.
    select e.* into v_row from public.entitlements e
     where e.original_transaction_id = p_original_transaction_id and e.environment = p_environment;
    if p_user is not null and v_row.user_id <> p_user then
      return jsonb_build_object('matched', false, 'reason', 'owned_by_other', 'user_id', null, 'applied', false);
    end if;
    return jsonb_build_object('matched', true, 'reason', null, 'user_id', v_row.user_id, 'applied', false,
      'kept_status', v_row.status, 'kept_expires_at', v_row.expires_at);
  end if;
  return jsonb_build_object('matched', true, 'reason', null, 'user_id', v_user, 'applied', v_rows > 0);
end
$$;

-- ================================================================= 3 · blocks have a direction
-- One row per pair still holds for requests and friendships; a block is a row of the person who made it, so both sides
-- can block each other and neither can delete the other's row.
drop index if exists public.friendships_pair_key;
create unique index friendships_pair_key
  on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id)) where status <> 'blocked';
create unique index if not exists friendships_block_key on public.friendships (requester_id, addressee_id) where status = 'blocked';

create or replace function public.block_user(p_other uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  if p_other = v_me then raise exception 'invalid_target' using errcode = '22023'; end if;
  delete from public.friendships f
   where f.status <> 'blocked'
     and ((f.requester_id = v_me and f.addressee_id = p_other) or (f.requester_id = p_other and f.addressee_id = v_me));
  insert into public.friendships (requester_id, addressee_id, status, responded_at)
  values (v_me, p_other, 'blocked', now())
  on conflict do nothing;
end
$$;

-- "Turn social off" removes every edge of mine, but not a block somebody else put on me.
create or replace function public.delete_my_profile()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  delete from public.follows where follower_id = v_me or followee_id = v_me;
  delete from public.friendships f
   where f.requester_id = v_me or (f.addressee_id = v_me and f.status <> 'blocked');
  delete from public.public_profiles where user_id = v_me;
end
$$;

-- ================================================================= 4 · weekly workouts
-- Finished workouts since Monday 00:00 UTC, without the sets told in the first questions. Internal: only the definer
-- functions below call it, after their own visibility rules.
create or replace function public.social_weekly_workouts(p_user uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select least(count(*), 50)::integer
    from public.workouts w
   where w.user_id = p_user and w.deleted_at is null and w.ended_at is not null and w.source <> 'onboarding'
     and w.started_at >= date_trunc('week', now() at time zone 'utc') at time zone 'utc'
$$;
revoke all on function public.social_weekly_workouts(uuid) from public, anon, authenticated;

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
      'weekly_workouts', case when v_state ->> 'activity' = 'visible' then public.social_weekly_workouts(v_owner) else 0 end,
      'score', case when v_self or v_p.share_score then v_p.shared_overall_score end,
      'score_provisional', case when v_self or v_p.share_score then v_p.shared_score_provisional else false end,
      'workouts_total', case when v_state ->> 'activity' = 'visible' then (select count(*) from public.workouts w
                          where w.user_id = v_owner and w.deleted_at is null and w.ended_at is not null and w.source <> 'onboarding') else 0 end);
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
       where w.user_id = v_owner and w.deleted_at is null and w.ended_at is not null and w.source <> 'onboarding'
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
               when 'weekly' then case when m.user_id = v_me or m.share_activity <> 'off' then public.social_weekly_workouts(m.user_id) end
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
               when 'weekly' then case when m.user_id = v_me or m.share_activity <> 'off' then public.social_weekly_workouts(m.user_id) end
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
           case when f.status = 'accepted' and p.share_activity <> 'off' then public.social_weekly_workouts(p.user_id) end
    from public.friendships f
    join public.public_profiles p
      on p.user_id = case when f.requester_id = v_me then f.addressee_id else f.requester_id end
    where (f.requester_id = v_me or f.addressee_id = v_me)
      -- a block hides me from them, never them from me
      and (f.status <> 'blocked' or f.requester_id = v_me)
    order by f.status, p.username;
end
$function$;

-- ================================================================= 5 · weights to the gram
alter table public.sets alter column weight_kg type numeric(7, 3);
alter table public.personal_records alter column value type numeric(11, 3);

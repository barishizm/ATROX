-- schema_32 · Follow graph: followers / following, private or open accounts, and per-category sharing.
--   follows            one row per directed edge (follower -> followee): pending | accepted. No client writes.
--   public_profiles    + bio, is_private (follow requests need approval) and four sharing levels
--                      (activity, programs, records, body weight): off | followers | everyone. All default to off.
--   profile_view()     one security definer read that assembles another user's profile from THEIR rows, applying the
--                      owner's flags, the follow relation and blocks. The owner tables (workouts, routines, sets,
--                      personal_records, body_measurements) keep their owner-only RLS: nothing is loosened.
-- Additive: build 9 still calls send_request / list_social / friends_leaderboard. Accepted friendships are backfilled
-- as mutual follows and mirrored by triggers, so both client generations see the same people.

-- ---------------------------------------------------------------- profile columns
alter table public.public_profiles
  add column bio              text not null default '',
  add column avatar_mascot    text,
  add column avatar_photo     text,
  add column is_private       boolean not null default true,
  add column share_activity   text not null default 'off',
  add column share_programs   text not null default 'off',
  add column share_records    text not null default 'off',
  add column share_body_weight text not null default 'off',
  add constraint public_profiles_avatar_mascot_check check (avatar_mascot is null or avatar_mascot ~ '^[a-z][a-z0-9_]{0,31}$'),
  add constraint public_profiles_avatar_photo_check
    check (avatar_photo is null or (char_length(avatar_photo) <= 120 and avatar_photo ~ ('^' || user_id::text || '/[A-Za-z0-9_.-]+$'))),
  add constraint public_profiles_bio_check check (char_length(bio) <= 120 and public.social_text_ok(bio)),
  add constraint public_profiles_share_activity_check check (share_activity in ('off', 'followers', 'everyone')),
  add constraint public_profiles_share_programs_check check (share_programs in ('off', 'followers', 'everyone')),
  add constraint public_profiles_share_records_check check (share_records in ('off', 'followers', 'everyone')),
  add constraint public_profiles_share_body_weight_check check (share_body_weight in ('off', 'followers', 'everyone'));

-- ---------------------------------------------------------------- follows
create table public.follows (
  follower_id  uuid not null references auth.users (id) on delete cascade,
  followee_id  uuid not null references auth.users (id) on delete cascade,
  status       text not null default 'accepted',
  created_at   timestamptz not null default now(),
  responded_at timestamptz,

  primary key (follower_id, followee_id),
  constraint follows_status_check check (status in ('pending', 'accepted')),
  constraint follows_distinct_check check (follower_id <> followee_id)
);
create index follows_followee_idx on public.follows (followee_id, status, created_at desc);
create index follows_follower_idx on public.follows (follower_id, status, created_at desc);

alter table public.follows enable row level security;
revoke all on public.follows from anon, authenticated;
grant select on public.follows to authenticated;
create policy follows_select_parties on public.follows
  for select to authenticated
  using (follower_id = (select auth.uid()) or followee_id = (select auth.uid()));

-- Existing accepted friendships become mutual follows.
insert into public.follows (follower_id, followee_id, status, responded_at)
select f.requester_id, f.addressee_id, 'accepted', now() from public.friendships f where f.status = 'accepted'
union all
select f.addressee_id, f.requester_id, 'accepted', now() from public.friendships f where f.status = 'accepted'
on conflict do nothing;

-- ---------------------------------------------------------------- helpers
-- Same answer-only-for-the-caller rule as social_are_friends (schema_23): nobody probes third parties.
create function public.social_follows(p_follower uuid, p_followee uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) in (p_follower, p_followee)
     and exists (
       select 1 from public.follows f
       where f.follower_id = p_follower and f.followee_id = p_followee and f.status = 'accepted')
$$;

-- Legacy friendships and follows stay in step.
create function public.social_mirror_friendship()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if old.status = 'accepted' then
      delete from public.follows f
       where (f.follower_id = old.requester_id and f.followee_id = old.addressee_id)
          or (f.follower_id = old.addressee_id and f.followee_id = old.requester_id);
    end if;
    return old;
  end if;
  if new.status = 'accepted' then
    insert into public.follows (follower_id, followee_id, status, responded_at)
    values (new.requester_id, new.addressee_id, 'accepted', now()),
           (new.addressee_id, new.requester_id, 'accepted', now())
    on conflict (follower_id, followee_id) do update set status = 'accepted', responded_at = now();
  elsif new.status = 'blocked' then
    -- a block cuts every edge between the two, in both directions
    delete from public.follows f
     where (f.follower_id = new.requester_id and f.followee_id = new.addressee_id)
        or (f.follower_id = new.addressee_id and f.followee_id = new.requester_id);
  end if;
  return new;
end
$$;
create trigger friendships_mirror_follows
  after insert or update or delete on public.friendships
  for each row execute function public.social_mirror_friendship();

-- Profiles are readable by accepted followers too (the select policy used friends only).
drop policy public_profiles_select on public.public_profiles;
create policy public_profiles_select on public.public_profiles
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or (
      not public.social_is_blocked((select auth.uid()), user_id)
      and (
        is_discoverable
        or public.social_are_friends((select auth.uid()), user_id)
        or public.social_follows((select auth.uid()), user_id)
        or public.social_follows(user_id, (select auth.uid()))
      )
    )
  );

-- "Turn social off" also removes every follow edge.
create or replace function public.delete_my_profile()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  delete from public.follows where follower_id = v_me or followee_id = v_me;
  delete from public.friendships where requester_id = v_me or addressee_id = v_me;
  delete from public.public_profiles where user_id = v_me;
end
$$;

-- ---------------------------------------------------------------- avatar photos
-- Private bucket: a photo is personal data, so there is no public URL. It is readable by its owner and by whoever may see
-- the owner's profile header (the `public_profiles` select policy: blocks hide it both ways), through the authenticated
-- download endpoint only. Object names are `<user id>/<random>.jpg`; each user writes only inside their own folder.
-- The client sends a 512 px JPEG. Photos are removed when replaced, when social is turned off and when the account is
-- deleted (delete-account removes the whole `<user id>/` folder through the Storage API).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 524288, array['image/jpeg'])
on conflict (id) do update
  set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy avatars_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
-- Own folder (also needed for the owner's list/remove calls), or a photo of a profile I may see; the subquery runs under
-- the caller's rights, so the profile rules (discoverable / follow relation / blocks) decide.
create policy avatars_select_visible on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or exists (select 1 from public.public_profiles p where p.avatar_photo = name)
    )
  );
create index public_profiles_avatar_photo_idx on public.public_profiles (avatar_photo) where avatar_photo is not null;
create policy avatars_update_own on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy avatars_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------- my profile (superset of upsert_my_profile)
create function public.update_my_social_profile(
  p_username text, p_display_name text, p_bio text, p_avatar_emoji text, p_avatar_color text,
  p_is_discoverable boolean, p_is_private boolean, p_share_score boolean,
  p_share_activity text, p_share_programs text, p_share_records text, p_share_body_weight text,
  p_avatar_mascot text default null, p_avatar_photo text default null)
returns public.public_profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me   uuid := public.social_uid();
  v_name text := lower(btrim(p_username));
  v_disp text := btrim(p_display_name);
  v_bio  text := btrim(coalesce(p_bio, ''));
  v_row  public.public_profiles;
  v_mascot text := nullif(btrim(coalesce(p_avatar_mascot, '')), '');
  v_photo  text := nullif(btrim(coalesce(p_avatar_photo, '')), '');
begin
  if not public.social_username_ok(v_name) then raise exception 'invalid_username' using errcode = '22023'; end if;
  if char_length(v_disp) not between 1 and 30 or not public.social_text_ok(v_disp) then
    raise exception 'invalid_display_name' using errcode = '22023';
  end if;
  if char_length(v_bio) > 120 or not public.social_text_ok(v_bio) then
    raise exception 'invalid_bio' using errcode = '22023';
  end if;
  if v_mascot is not null and v_mascot !~ '^[a-z][a-z0-9_]{0,31}$' then raise exception 'invalid_avatar' using errcode = '22023'; end if;
  if v_photo is not null and (char_length(v_photo) > 120 or v_photo !~ ('^' || v_me::text || '/[A-Za-z0-9_.-]+$')) then
    raise exception 'invalid_avatar' using errcode = '22023';
  end if;
  if coalesce(p_share_activity, 'off') not in ('off', 'followers', 'everyone')
     or coalesce(p_share_programs, 'off') not in ('off', 'followers', 'everyone')
     or coalesce(p_share_records, 'off') not in ('off', 'followers', 'everyone')
     or coalesce(p_share_body_weight, 'off') not in ('off', 'followers', 'everyone') then
    raise exception 'invalid_visibility' using errcode = '22023';
  end if;
  begin
    insert into public.public_profiles as p (
      user_id, username, display_name, bio, avatar_emoji, avatar_color, avatar_mascot, avatar_photo, is_discoverable, is_private, share_score,
      share_activity, share_programs, share_records, share_body_weight)
    values (v_me, v_name, v_disp, v_bio, coalesce(nullif(p_avatar_emoji, ''), '💪'),
            coalesce(nullif(p_avatar_color, ''), 'ember'), v_mascot, v_photo, coalesce(p_is_discoverable, false),
            coalesce(p_is_private, true), coalesce(p_share_score, false),
            coalesce(p_share_activity, 'off'), coalesce(p_share_programs, 'off'),
            coalesce(p_share_records, 'off'), coalesce(p_share_body_weight, 'off'))
    on conflict (user_id) do update
      set username = excluded.username, display_name = excluded.display_name, bio = excluded.bio,
          avatar_emoji = excluded.avatar_emoji, avatar_color = excluded.avatar_color,
          avatar_mascot = excluded.avatar_mascot, avatar_photo = excluded.avatar_photo,
          is_discoverable = excluded.is_discoverable, is_private = excluded.is_private,
          share_score = excluded.share_score, share_activity = excluded.share_activity,
          share_programs = excluded.share_programs, share_records = excluded.share_records,
          share_body_weight = excluded.share_body_weight,
          shared_overall_score = case when excluded.share_score then p.shared_overall_score end,
          shared_score_provisional = case when excluded.share_score then p.shared_score_provisional else false end,
          shared_score_updated_at = case when excluded.share_score then p.shared_score_updated_at end,
          updated_at = now()
    returning * into v_row;
  exception when unique_violation then
    raise exception 'username_taken' using errcode = '23505';
  end;
  -- Going open accepts everyone who was waiting.
  if not v_row.is_private then
    update public.follows set status = 'accepted', responded_at = now()
     where followee_id = v_me and status = 'pending';
  end if;
  return v_row;
end
$$;

-- ---------------------------------------------------------------- follow / unfollow
create type public.follow_person as (
  user_id       uuid,
  username      text,
  display_name  text,
  avatar_emoji  text,
  avatar_color  text,
  avatar_mascot text,
  avatar_photo  text,
  bio           text,
  is_private    boolean,
  i_follow      text,      -- none | requested | following
  follows_me    boolean,
  is_me         boolean
);

-- Shared projection for every list so the shape and the block rules live in one place.
create function public.social_follow_person(p_viewer uuid, p_user uuid)
returns public.follow_person
language sql
stable
security definer
set search_path = ''
as $$
  select row(
    p.user_id, p.username, p.display_name, p.avatar_emoji, p.avatar_color, p.avatar_mascot, p.avatar_photo, p.bio, p.is_private,
    coalesce((select case f.status when 'accepted' then 'following' else 'requested' end
                from public.follows f where f.follower_id = p_viewer and f.followee_id = p.user_id), 'none'),
    exists (select 1 from public.follows f
             where f.follower_id = p.user_id and f.followee_id = p_viewer and f.status = 'accepted'),
    p.user_id = p_viewer
  )::public.follow_person
  from public.public_profiles p
  where p.user_id = p_user
$$;

create function public.follow_user(p_target uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid(); v_private boolean; v_status text;
begin
  perform public.social_hit(v_me, 'follow', 60, interval '1 hour');
  if p_target = v_me then raise exception 'invalid_target' using errcode = '22023'; end if;
  if not exists (select 1 from public.public_profiles where user_id = v_me) then
    raise exception 'profile_required' using errcode = '22023';
  end if;
  select p.is_private into v_private from public.public_profiles p where p.user_id = p_target;
  if not found then raise exception 'profile_required' using errcode = '22023'; end if;
  if public.social_is_blocked(v_me, p_target) then raise exception 'blocked' using errcode = '42501'; end if;

  select f.status into v_status from public.follows f where f.follower_id = v_me and f.followee_id = p_target;
  if found then return case v_status when 'accepted' then 'following' else 'requested' end; end if;

  insert into public.follows (follower_id, followee_id, status, responded_at)
  values (v_me, p_target, case when v_private then 'pending' else 'accepted' end,
          case when v_private then null else now() end);
  return case when v_private then 'requested' else 'following' end;
end
$$;

-- Unfollow, or cancel a pending request.
create function public.unfollow_user(p_target uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  delete from public.follows where follower_id = v_me and followee_id = p_target;
end
$$;

create function public.remove_follower(p_follower uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  delete from public.follows where follower_id = p_follower and followee_id = v_me;
end
$$;

create function public.respond_follow_request(p_follower uuid, p_accept boolean)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid();
begin
  if not exists (select 1 from public.follows f
                  where f.follower_id = p_follower and f.followee_id = v_me and f.status = 'pending') then
    raise exception 'no_such_request' using errcode = '22023';
  end if;
  if p_accept then
    update public.follows set status = 'accepted', responded_at = now()
     where follower_id = p_follower and followee_id = v_me;
    return 'accepted';
  end if;
  delete from public.follows where follower_id = p_follower and followee_id = v_me and status = 'pending';
  return 'declined';
end
$$;

-- ---------------------------------------------------------------- lists
-- p_kind: followers | following | requests (people waiting for my approval). p_user: whose list; null = mine.
-- Another person's lists are visible when their account is open or I follow them; blocks hide both ways.
create function public.list_follows(p_kind text, p_user uuid default null)
returns setof public.follow_person
language plpgsql
stable
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid(); v_owner uuid := coalesce(p_user, v_me);
begin
  if p_kind not in ('followers', 'following', 'requests') then raise exception 'invalid_kind' using errcode = '22023'; end if;
  if p_kind = 'requests' and v_owner <> v_me then return; end if;
  if v_owner <> v_me then
    if public.social_is_blocked(v_me, v_owner) then return; end if;
    if not exists (select 1 from public.public_profiles p
                    where p.user_id = v_owner and (not p.is_private or public.social_follows(v_me, v_owner))) then
      return;
    end if;
  end if;
  return query
    select (public.social_follow_person(v_me, other.id)).*
    from (
      select case when p_kind = 'following' then f.followee_id else f.follower_id end as id, f.created_at
        from public.follows f
       where case when p_kind = 'following' then f.follower_id = v_owner and f.status = 'accepted'
                  when p_kind = 'followers' then f.followee_id = v_owner and f.status = 'accepted'
                  else f.followee_id = v_owner and f.status = 'pending' end
    ) other
    where exists (select 1 from public.public_profiles p where p.user_id = other.id)
      and not public.social_is_blocked(v_me, other.id)
    order by other.created_at desc
    limit 300;
end
$$;

create function public.search_people(p_query text)
returns setof public.follow_person
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid(); v_q text := lower(btrim(p_query));
begin
  if char_length(v_q) < 2 or v_q !~ '^[a-z0-9_]+$' then return; end if;
  perform public.social_hit(v_me, 'search', 30, interval '1 minute');
  if not exists (select 1 from public.public_profiles where user_id = v_me) then return; end if;
  return query
    select (public.social_follow_person(v_me, p.user_id)).*
      from public.public_profiles p
     where p.is_discoverable and p.user_id <> v_me and p.username like v_q || '%'
       and not public.social_is_blocked(v_me, p.user_id)
     order by p.username
     limit 20;
end
$$;

-- An invite link or a tapped @name: exact username, found even when hidden from search.
create function public.resolve_person(p_username text)
returns setof public.follow_person
language plpgsql
security definer
set search_path = ''
as $$
declare v_me uuid := public.social_uid(); v_name text := lower(btrim(p_username));
begin
  if v_name !~ '^[a-z0-9_]{3,20}$' then return; end if;
  perform public.social_hit(v_me, 'invite', 30, interval '1 minute');
  if not exists (select 1 from public.public_profiles where user_id = v_me) then return; end if;
  return query
    select (public.social_follow_person(v_me, p.user_id)).*
      from public.public_profiles p
     where p.username = v_name and p.user_id <> v_me
       and not public.social_is_blocked(v_me, p.user_id);
end
$$;

-- ---------------------------------------------------------------- profile_view
-- Everything the profile screen shows, for me (p_user null) or for someone else. Sections the viewer may not see are
-- reported as 'locked' (the owner shares them with followers only) or 'hidden' (not shared at all); their data is
-- never read. A private account shows nothing but the header to people it has not accepted.
create function public.profile_view(p_user uuid default null, p_locale text default 'en')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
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
    v_stats := jsonb_build_object(
      'weekly_workouts', v_p.weekly_workouts,
      'score', case when v_self or v_p.share_score then v_p.shared_overall_score end,
      'score_provisional', case when v_self or v_p.share_score then v_p.shared_score_provisional else false end,
      'workouts_total', (select count(*) from public.workouts w
                          where w.user_id = v_owner and w.deleted_at is null and w.ended_at is not null));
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
$$;

-- ---------------------------------------------------------------- ranking over the people I follow
create type public.follow_ranking_row as (
  rank integer, user_id uuid, username text, display_name text, avatar_emoji text, avatar_color text,
  avatar_mascot text, avatar_photo text, value integer, provisional boolean, is_me boolean);

create function public.follow_leaderboard(p_period text)
returns setof public.follow_ranking_row
language plpgsql
stable
security definer
set search_path = ''
as $$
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
               when 'weekly' then m.weekly_workouts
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
$$;

-- ---------------------------------------------------------------- grants
revoke all on function
  public.social_follows(uuid, uuid), public.social_mirror_friendship(),
  public.social_follow_person(uuid, uuid),
  public.update_my_social_profile(text, text, text, text, text, boolean, boolean, boolean, text, text, text, text, text, text),
  public.follow_user(uuid), public.unfollow_user(uuid), public.remove_follower(uuid),
  public.respond_follow_request(uuid, boolean), public.list_follows(text, uuid), public.search_people(text),
  public.resolve_person(text), public.profile_view(uuid, text), public.follow_leaderboard(text)
  from public, anon, authenticated;

-- RLS policies call social_follows as the caller.
grant execute on function public.social_follows(uuid, uuid) to authenticated;
grant execute on function
  public.update_my_social_profile(text, text, text, text, text, boolean, boolean, boolean, text, text, text, text, text, text),
  public.follow_user(uuid), public.unfollow_user(uuid), public.remove_follower(uuid),
  public.respond_follow_request(uuid, boolean), public.list_follows(text, uuid), public.search_people(text),
  public.resolve_person(text), public.profile_view(uuid, text), public.follow_leaderboard(text)
  to authenticated;

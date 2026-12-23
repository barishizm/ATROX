-- Sets that are held instead of repeated (plank, wall sit, stretches): how long, in seconds. Null = a set of repetitions.
-- A timed set has no repetitions, so volume, records and the Strength Score leave it alone without knowing about it. The
-- owner-only RLS policies on public.sets cover the new column.
--
-- The app logs times only when `ServerSchema.hasSetDuration` is on: run this migration first, then switch the flag in the
-- next build (docs/BLOCKED.md X6).
set local lock_timeout = '10s';
alter table public.sets
  add column if not exists duration_seconds integer,
  drop constraint if exists sets_duration_check,
  add constraint sets_duration_check
    check (duration_seconds is null or (duration_seconds between 1 and 3600 and reps = 0));

-- Same function as in schema_12; the longest hold is the top set of an exercise that is held, with its seconds.
create or replace function public.coach_exercise_history(p_exercise_id text, p_weeks integer default 8, p_locale text default 'en')
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_custom uuid;
  v_catalog text;
  v_since timestamptz := now() - make_interval(weeks => greatest(least(coalesce(p_weeks, 8), 52), 1));
begin
  if p_exercise_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select c.id into v_custom from public.custom_exercises c
     where c.id = p_exercise_id::uuid and c.deleted_at is null;
    if v_custom is null then return null; end if;
  else
    select e.id into v_catalog from public.exercises e where e.id = p_exercise_id;
    if v_catalog is null then return null; end if;
  end if;

  return jsonb_build_object(
    'exercise', jsonb_build_object('id', p_exercise_id, 'name', public.coach_exercise_name(v_catalog, v_custom, p_locale)),
    'weeks', greatest(least(coalesce(p_weeks, 8), 52), 1),
    'sessions', coalesce((
      select jsonb_agg(session order by session ->> 'date')
      from (
        select jsonb_build_object(
          'date', (w.started_at at time zone 'UTC')::date,
          'top_set', (select jsonb_build_object('kg', round(s2.weight_kg, 1), 'reps', s2.reps)
                             || case when s2.duration_seconds is null then '{}'::jsonb
                                     else jsonb_build_object('seconds', s2.duration_seconds) end
                        from public.sets s2
                       where s2.workout_exercise_id = we.id and s2.deleted_at is null and s2.is_completed
                         and s2.set_type <> 'warmup'
                       order by s2.weight_kg desc, s2.reps desc, s2.duration_seconds desc nulls last limit 1),
          'working_sets', count(s.id),
          'volume_kg', coalesce(round(sum(s.weight_kg * s.reps)), 0)
        ) as session
        from public.workout_exercises we
        join public.workouts w on w.id = we.workout_id and w.deleted_at is null
        left join public.sets s on s.workout_exercise_id = we.id and s.deleted_at is null
                               and s.is_completed and s.set_type <> 'warmup'
        where we.deleted_at is null and w.started_at >= v_since
          and (we.exercise_id = v_catalog or we.custom_exercise_id = v_custom)
        group by we.id, w.started_at
        order by w.started_at desc
        limit 30
      ) t
    ), '[]'::jsonb),
    'e1rm_records', coalesce((
      select jsonb_agg(jsonb_build_object('date', r.date, 'kg', round(r.value, 1)) order by r.date)
      from (select pr.date, pr.value from public.personal_records pr
             where pr.deleted_at is null and pr.kind = 'e1rm' and pr.date >= v_since::date
               and (pr.exercise_id = v_catalog or pr.custom_exercise_id = v_custom)
             order by pr.date desc limit 12) r
    ), '[]'::jsonb)
  );
end
$$;

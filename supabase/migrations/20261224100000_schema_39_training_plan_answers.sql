-- Two answers of the first setup that lived on the device only: the muscles someone wants to train more and the
-- weekdays they train on. Synced with the rest of the profile; empty = balanced / never asked. The owner-only RLS
-- policies on public.profiles cover the new columns, and nothing that reads this table for others selects them.
--
-- The app sends these columns only when `ServerSchema.hasTrainingPlanColumns` is on: run this migration first, then
-- switch the flag in the next build (docs/BLOCKED.md X16).
set local lock_timeout = '10s';
alter table public.profiles
  add column focus_muscles text[] not null default '{}',
  add column training_days smallint[] not null default '{}',
  add constraint profiles_focus_muscles_check check (
    cardinality(focus_muscles) <= 3
    and focus_muscles <@ array[
      'abdominals', 'abductors', 'adductors', 'biceps', 'calves', 'chest', 'forearms', 'glutes', 'hamstrings', 'lats',
      'lower_back', 'middle_back', 'neck', 'quadriceps', 'shoulders', 'traps', 'triceps'
    ]::text[]
  ),
  add constraint profiles_training_days_check check (
    cardinality(training_days) <= 7 and training_days <@ array[1, 2, 3, 4, 5, 6, 7]::smallint[]
  );

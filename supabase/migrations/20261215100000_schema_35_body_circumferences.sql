-- Tape measurements: thirteen optional circumferences (cm) on a weigh-in, entered on the Add Measurements screen.
-- Synced like the other body_measurements columns; null = not measured. The existing owner-only RLS policies on
-- public.body_measurements cover the new columns. Nothing that reads this table for others (follow graph, coach
-- context) selects them: both name their columns.
--
-- The app sends every DTO column, so this migration must reach a project before an app build with SchemaV11 syncs
-- against it.

alter table public.body_measurements
  add column neck_cm            numeric(4, 1),
  add column shoulder_cm        numeric(4, 1),
  add column chest_cm           numeric(4, 1),
  add column right_arm_cm       numeric(4, 1),
  add column left_arm_cm        numeric(4, 1),
  add column right_forearm_cm   numeric(4, 1),
  add column left_forearm_cm    numeric(4, 1),
  add column waist_cm           numeric(4, 1),
  add column hip_cm             numeric(4, 1),
  add column right_thigh_cm     numeric(4, 1),
  add column left_thigh_cm      numeric(4, 1),
  add column right_calf_cm      numeric(4, 1),
  add column left_calf_cm       numeric(4, 1),
  add constraint body_measurements_circumferences_check check (
    coalesce(neck_cm, 10) between 10 and 250
    and coalesce(shoulder_cm, 10) between 10 and 250
    and coalesce(chest_cm, 10) between 10 and 250
    and coalesce(right_arm_cm, 10) between 10 and 250
    and coalesce(left_arm_cm, 10) between 10 and 250
    and coalesce(right_forearm_cm, 10) between 10 and 250
    and coalesce(left_forearm_cm, 10) between 10 and 250
    and coalesce(waist_cm, 10) between 10 and 250
    and coalesce(hip_cm, 10) between 10 and 250
    and coalesce(right_thigh_cm, 10) between 10 and 250
    and coalesce(left_thigh_cm, 10) between 10 and 250
    and coalesce(right_calf_cm, 10) between 10 and 250
    and coalesce(left_calf_cm, 10) between 10 and 250
  );

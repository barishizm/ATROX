-- A user report has to be looked at within 24 hours (App Review 1.2, docs/BLOCKED.md X13): the owner gets an e-mail.
--
-- A job looks every 15 minutes instead of a trigger on the table, so a mail that cannot be sent never disturbs the
-- person reporting, and a failed one is sent again. The e-mail says how many reports wait and why, not who or what was
-- written: that stays in the database.
--
-- Off until both secrets are in Vault (Dashboard > Integrations > Vault): `resend_api_key`, `report_alert_to`.

alter table public.reports
  add column alerted_at timestamptz,
  add column alert_request_id bigint;
create index reports_not_alerted_idx on public.reports (created_at) where alerted_at is null;

-- Returns how many reports the e-mail queued by this call names.
create function public.send_report_alert()
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_key text;
  v_to text;
  v_ids uuid[];
  v_reasons text;
  v_oldest timestamptz;
  v_request bigint;
begin
  select max(s.decrypted_secret) filter (where s.name = 'resend_api_key'),
         max(s.decrypted_secret) filter (where s.name = 'report_alert_to')
    into v_key, v_to
    from vault.decrypted_secrets s
   where s.name in ('resend_api_key', 'report_alert_to');
  if v_key is null or v_to is null then return 0; end if;

  update public.reports r set alerted_at = now()
    from net._http_response h
   where r.alerted_at is null and h.id = r.alert_request_id and h.status_code between 200 and 299;

  -- The ids are fixed first: a report that arrives meanwhile waits for the next run.
  select array_agg(r.id), min(r.created_at) into v_ids, v_oldest from public.reports r where r.alerted_at is null;
  if v_ids is null then return 0; end if;
  select string_agg(c.reason || ': ' || c.n, ', ' order by c.reason) into v_reasons
    from (select r.reason, count(*) as n from public.reports r where r.id = any (v_ids) group by r.reason) c;

  v_request := net.http_post(
    url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_key),
    body := jsonb_build_object(
      'from', 'ATROX <noreply@mail.atrox.online>',
      'to', jsonb_build_array(v_to),
      'subject', 'ATROX: ' || cardinality(v_ids) || ' yeni kullanıcı şikâyeti',
      'text', 'Bekleyen şikâyet: ' || cardinality(v_ids) || ' (' || v_reasons || ')' || E'\n'
        || 'En eskisi: ' || to_char(v_oldest at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC' || E'\n\n'
        || 'İlk 24 saat içinde bakılması gerekiyor: Supabase > Table Editor > reports.'
    ),
    timeout_milliseconds := 10000
  );
  update public.reports set alert_request_id = v_request where id = any (v_ids);
  return cardinality(v_ids);
end;
$$;

revoke all on function public.send_report_alert() from public, anon, authenticated;
grant execute on function public.send_report_alert() to service_role;

do $cron$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net with schema extensions;
  end if;
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.unschedule(jobid) from cron.job where jobname = 'send-report-alert';
    perform cron.schedule('send-report-alert', '*/15 * * * *', 'select public.send_report_alert()');
  end if;
end
$cron$;

-- The owner is told about new reports (schema_42).
begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

select tests.create_two_users();
insert into public.reports (reporter_id, reported_id, reason, note) values
  (tests.user_a(), tests.user_b(), 'spam', 'a private note'),
  (tests.user_b(), tests.user_a(), 'harassment', null);

select is(public.send_report_alert(), 0, 'nothing is sent without the secrets');
select is((select count(*) from public.reports where alert_request_id is not null), 0::bigint, 'and nothing is marked');

select vault.create_secret('test-key', 'resend_api_key');
select vault.create_secret('owner@example.com', 'report_alert_to');
select is(public.send_report_alert(), 2, 'both reports go into one e-mail');
select is((select count(distinct alert_request_id) from public.reports), 1::bigint, 'one request for both');
select ok((select convert_from(q.body, 'UTF8') like '%harassment: 1, spam: 1%' from net.http_request_queue q
  where q.id = (select max(alert_request_id) from public.reports)), 'the e-mail names the reasons');
select ok((select convert_from(q.body, 'UTF8') not like '%private note%' from net.http_request_queue q
  where q.id = (select max(alert_request_id) from public.reports)), 'but not what was written');
select is((select count(*) from public.reports where alerted_at is not null), 0::bigint, 'not told before the mail service answered');
select is(public.send_report_alert(), 2, 'without a good answer the e-mail is sent again');

select ok(not has_function_privilege('authenticated', 'public.send_report_alert()', 'execute'), 'clients cannot send it');
select ok(not has_function_privilege('anon', 'public.send_report_alert()', 'execute'), 'nor can anon');

select * from finish();
rollback;

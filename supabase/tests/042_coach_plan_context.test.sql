-- Focus muscles and the weight plan in the coach's context (schema_40).
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

select tests.create_two_users();
insert into public.profiles (id, user_id, birth_date, height_cm, experience, goal, weekly_frequency, equipment_access, focus_muscles)
values ('79000000-0000-0000-0000-00000000000a', tests.user_a(), '1995-03-02', 180, 'none', 'fat_loss', 3, 'full_gym', '{glutes,lats}');
insert into public.diary_logs (id, user_id, kind, at, amount, quantity, label, text)
values ('79000000-0000-0000-0000-000000000001', tests.user_a(), 'goal_weight', now() - interval '90 days', 70, 82, 'lose/gentle', '{"input":"private"}'),
       ('79000000-0000-0000-0000-000000000002', tests.user_a(), 'goal_weight', now() - interval '10 days', 74, 80, 'lose/steady', '{"input":"private"}');

select tests.authenticate_as(tests.user_a());
select is(public.coach_user_context('en') -> 'profile' -> 'focus_muscles', '["glutes", "lats"]'::jsonb, 'the focus muscles are there');
select is(public.coach_user_context('en') -> 'weight_plan' ->> 'goal_kg', '74.0', 'the newest plan counts');
select is(public.coach_user_context('en') -> 'weight_plan' ->> 'direction', 'lose', 'with its direction');
select ok(public.coach_user_context('en')::text !~ 'private', 'the stored calculation is not handed over');

select tests.authenticate_as(tests.user_b());
select is(public.coach_user_context('en') -> 'weight_plan', 'null'::jsonb, 'nobody else sees the plan');

reset role;
update public.diary_logs set label = 'maintain/steady' where id = '79000000-0000-0000-0000-000000000002';
select tests.authenticate_as(tests.user_a());
select is(public.coach_user_context('en') -> 'weight_plan' -> 'goal_kg', 'null'::jsonb, 'keeping the weight has no goal weight');

reset role;
update public.diary_logs set label = '' where user_id = tests.user_a();
select tests.authenticate_as(tests.user_a());
select is(public.coach_user_context('en') -> 'weight_plan', 'null'::jsonb, 'a goal of an older app version is no plan');

select * from finish();
rollback;

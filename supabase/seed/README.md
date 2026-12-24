# supabase/seed/

Seed data for the local database. There is none at the moment: the tests create their own users and rows.

`supabase db reset` applies every `*.sql` file in this folder after the migrations, in alphabetical order (`[db.seed]` in
[`config.toml`](../config.toml)).

When you add a file:

- Give it a numeric prefix, for example `01_test_users.sql`.
- Make it repeatable: fixed UUIDs and `on conflict do nothing`.
- Use no real user data and no secrets. Test accounts get addresses under `example.test`.
- Never apply it to staging or production.

The exercise catalogue does not belong here. It is published with `catalog-seed` from [`tools/catalog`](../../tools/README.md).

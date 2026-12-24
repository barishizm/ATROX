# supabase/tests/

pgTAP tests of the schema, the policies and the database functions.

```bash
supabase db reset && supabase test db
```

CI runs them in the `database` job of [`core.yml`](../../.github/workflows/core.yml), followed by the security advisors.

## Conventions

- One file per area, named `NNN_<area>.test.sql`.
- A file starts with `begin;` and ends with `select * from finish(); rollback;`, so it leaves nothing behind.
- To act as a user, call `tests.create_two_users()` and `tests.authenticate_as(tests.user_a())`; go back with `tests.clear_authentication()`.

## Shared files

| File | Purpose |
|---|---|
| `000_rls_helpers.test.sql` | The `tests` helper schema and the table registry. The only file that is committed instead of rolled back; it runs first |
| `001_rls_audit.test.sql` | Fails when a public table has RLS off, has no policy, is missing from the registry or has a policy that is too wide |
| `020_rls_matrix.test.sql` | Checks the same RLS properties for every registered table |

## Adding a table

1. Add it to exactly one class of the registry in `000_rls_helpers.test.sql`:

   | Class | Meaning |
   |---|---|
   | `owner_tables` | Rows belong to one user, who reads and writes them |
   | `owner_readonly_tables` | The user reads their rows; only the server writes |
   | `social_tables` | Access follows the social rules |
   | `anonymous_tables` | Tables without a link to a user, not open to the app |
   | `catalog_tables` | Readable by everyone, written by the server |
   | `signed_in_reference_tables` | Readable by signed-in users only |
   | `admin_tables` | Read by signed-in users, written by admins |

2. Write its row-level tests in a new file, including one that proves another user cannot reach the rows.

The audit fails until the table is registered.

# supabase/

The backend: Postgres schema, sign-in, Edge Functions and storage. Row level security is on for every table.

| Path | Contents |
|---|---|
| `migrations/` | Schema, policies and database functions, in order of their time stamp |
| `functions/` | Edge Functions (Deno); shared code in `functions/_shared/` |
| `templates/` | Sign-in e-mails, in Turkish and English |
| [`seed/`](seed/README.md) | Seed data for the local database |
| [`tests/`](tests/README.md) | pgTAP tests of schema and policies |
| `config.toml` | Settings of the local stack |

Design: [`docs/02-MIMARI.md`](../docs/02-MIMARI.md). Coach: [`docs/04-AI-KOC.md`](../docs/04-AI-KOC.md).

## Edge Functions

| Function | Purpose |
|---|---|
| `coach-chat` | AI Coach: consent, quota, context, tools and the streamed answer |
| `coach-digest` | Short coach comment after a workout or on the weekly summary (Pro) |
| `food-analyze` | Calories and macros from a meal photo or description |
| `verify-purchase` | Verifies a StoreKit 2 transaction and records the entitlement |
| `appstore-notifications` | App Store Server Notifications V2 |
| `publish-score` | Checks and writes the score a user chose to share |
| `contribute` | Anonymous monthly contribution to the model |
| `export-data` | All data of the user as JSON |
| `delete-account` | Revokes the Apple token, deletes the rows and the account |

`handler.ts` holds the logic and gets its dependencies passed in, so it can be tested without a network; `index.ts` connects it to Supabase.
All functions need a signed-in user except `appstore-notifications`, which Apple calls and which checks Apple's signature instead.

## Commands

Run them in the repository root. The local stack needs Docker or a compatible runtime.

```bash
supabase start                                              # local stack
supabase db reset                                           # migrations and seed data
supabase test db                                            # pgTAP
deno lint supabase/functions
deno test --allow-env --allow-read supabase/functions
```

[`core.yml`](../.github/workflows/core.yml) runs the same tests and the security advisors.

`functions/coach-chat/evals/` holds the evaluation scenarios of the coach. They call the real DeepSeek API and are started by hand; a failure
in the safety category blocks a release.

## Deploying

Migrations and functions go to staging first, then to production. A migration that has been applied is never edited; add a new one.
Keys are stored only as Edge Function secrets, separately for each project; their names are in [`docs/KURULUM.md`](../docs/KURULUM.md).

The admin role is granted with SQL only; see [`docs/ADMIN.md`](../docs/ADMIN.md).

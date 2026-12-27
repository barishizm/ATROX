# Server backup

The Free plan of Supabase has no backups, so `backup.py` saves a copy of the production database on the owner's Mac.

```bash
python3 tools/backup/backup.py --project-ref <ref> --folder yedek
```

It writes `yedek/atrox-<time>.json.gz`, which replaces the copy before it. It only reads from the server. The file holds
personal data and password hashes: `yedek/` is ignored by Git; never commit or share it.

It runs every Sunday at 13:00 as a scheduled task of the Claude app ("ATROX haftalık sunucu yedeği"), from a copy of the script
in the main checkout: after a change here, copy `backup.py` to `yedek/` again. A launchd job does not work: macOS keeps
background jobs out of the Documents folder.

Not in a backup: files in Storage (exercise images, recipe photos), function secrets, Vault, sessions (people sign in again).

## Restoring

Not rehearsed on an empty project yet. On 27 December 2026 the 44 tables that hold no exercise catalogue were read back with
`json_populate_recordset` and matched the server row for row.

1. Create the schema: `supabase db push` on the empty project.
2. In one transaction, first `set local session_replication_role = replica;` (no triggers, any table order).
3. For each table in the file, empty the rows that the migrations put there, then insert
   `select <columns> from json_populate_recordset(null::<table>, '<rows>')`.
   Leave out the generated columns: `auth.users.confirmed_at`, `auth.identities.email`,
   `public.exercise_translations.search_text`. `public.admin_audit.id` is an identity column: set its sequence afterwards.
4. Set the function secrets and the Vault entries again (`docs/KURULUM.md`), and deploy the functions.

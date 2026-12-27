#!/usr/bin/env python3
"""Save a copy of the production database on this Mac. The Free plan of Supabase has no backups of its own.

Usage: python3 backup.py --project-ref <ref> [--folder ~/ATROX-yedekler]   Exit code 1 when no good copy was made.

- One read-only statement reads every table, so all tables are from the same moment.
- Holds the schemas `public` and `billing` and the accounts (`auth.users`, `auth.identities`). Not in it: files in
  Storage, function secrets, Vault, sessions. The schema is in `supabase/migrations`.
- The file has personal data and password hashes: it is readable by its owner only. Keep it out of the repository and
  out of shared folders.
- Copies older than 30 days are deleted, as the privacy page promises, and only after a new copy was written.
Uses the signed-in `supabase` CLI; no key is read or stored. How to restore: README.md in this folder.
"""

import argparse
import gzip
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

KEEP_DAYS = 30
NAME = re.compile(r"^atrox-(\d{8}T\d{6}Z)\.json\.gz$")
STAMP = "%Y%m%dT%H%M%SZ"
MUST_HAVE = {"auth.users", "auth.identities", "public.profiles", "public.workouts", "public.sets"}

LIST_TABLES = """
select n.nspname || '.' || c.relname as name
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.relkind in ('r', 'p') and not c.relispartition
  and (n.nspname in ('public', 'billing') or (n.nspname = 'auth' and c.relname in ('users', 'identities')))
order by 1
"""


def quoted(name):
    schema, table = name.split(".", 1)
    return ".".join('"' + part.replace('"', '""') + '"' for part in (schema, table))


def snapshot_sql(tables):
    parts = [
        "select '{}' as name, count(*) as n, coalesce(json_agg(t), '[]')::text as data from {} t".format(
            name.replace("'", "''"), quoted(name)
        )
        for name in tables
    ]
    return "\nunion all\n".join(parts)


def rows_of(output):
    """The rows in the CLI's answer, which may have notices around the JSON."""
    return json.loads(output[output.index("{") : output.rindex("}") + 1])["rows"]


def checked(rows, tables):
    """Tables by name, or ValueError when a table is missing or does not hold as many rows as the server counted."""
    result = {row["name"]: json.loads(row["data"]) for row in rows}
    missing = (set(tables) | MUST_HAVE) - set(result)
    if missing:
        raise ValueError("missing tables: " + ", ".join(sorted(missing)))
    short = [row["name"] for row in rows if len(result[row["name"]]) != int(row["n"])]
    if short:
        raise ValueError("incomplete tables: " + ", ".join(sorted(short)))
    return result


def expired(names, now):
    """Our own files older than KEEP_DAYS. Any other name is left alone."""
    limit = now - timedelta(days=KEEP_DAYS)
    matches = [match for match in map(NAME.match, names) if match]
    return [m.group(0) for m in matches if datetime.strptime(m.group(1), STAMP).replace(tzinfo=timezone.utc) < limit]


def query(ref, sql):
    with tempfile.TemporaryDirectory() as folder:
        file = Path(folder) / "query.sql"
        file.write_text(sql)
        command = ["supabase", "db", "query", "--linked", "--project-ref", ref, "--workdir", folder]
        done = subprocess.run([*command, "-o", "json", "--file", str(file)], capture_output=True, text=True, timeout=300)
    if done.returncode != 0:
        raise RuntimeError("the supabase CLI failed: " + done.stderr.strip()[-400:])
    return rows_of(done.stdout)


def save(folder, name, content):
    """Write beside the final name first, so a broken copy never looks like a good one."""
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    part = folder / (name + ".part")
    descriptor = os.open(part, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(descriptor, "wb") as raw, gzip.open(raw, "wt", encoding="utf-8") as file:
        json.dump(content, file, ensure_ascii=False)
    with gzip.open(part, "rt", encoding="utf-8") as file:
        if json.load(file) != content:
            raise ValueError("the file on disk differs from what was read")
    part.replace(folder / name)
    return folder / name


def main():
    parser = argparse.ArgumentParser(description="Save a copy of the production database on this Mac.")
    parser.add_argument("--project-ref", required=True)
    parser.add_argument("--folder", type=Path, default=Path.home() / "ATROX-yedekler")
    options = parser.parse_args()
    now = datetime.now(timezone.utc)
    try:
        tables = [row["name"] for row in query(options.project_ref, LIST_TABLES)]
        data = checked(query(options.project_ref, snapshot_sql(tables)), tables)
        file = save(options.folder, f"atrox-{now.strftime(STAMP)}.json.gz", {"taken_at": now.isoformat(), "tables": data})
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        print(f"{now.isoformat()} NO BACKUP: {error}", file=sys.stderr)
        return 1
    for name in expired(os.listdir(options.folder), now):
        (options.folder / name).unlink()
    rows = sum(len(table) for table in data.values())
    print(f"{now.isoformat()} saved {file.name}: {len(data)} tables, {rows} rows, {file.stat().st_size // 1024} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

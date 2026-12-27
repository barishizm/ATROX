#!/usr/bin/env python3
"""Save a copy of the production database on this Mac. The Free plan of Supabase has no backups of its own.

Usage: python3 backup.py --project-ref <ref> --folder <folder>   Exit code 1 when no good copy was made.

- One read-only statement reads every table, so all tables are from the same moment.
- Holds the schemas `public` and `billing` and the accounts (`auth.users`, `auth.identities`). Not in it: files in
  Storage, function secrets, Vault, sessions. The schema is in `supabase/migrations`.
- The file has personal data and password hashes: only its owner can read it, and the folder hides itself from Git.
- There is one copy: a new one replaces the old one once it is written and read back. When the new one has less than
  half of the old one's rows (catalogue aside), both stay and the exit code is 1, so a loss on the server does not wipe the good copy.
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
from datetime import datetime, timezone
from pathlib import Path

NAME = re.compile(r"^atrox-\d{8}T\d{6}Z\.json\.gz$")
STAMP = "%Y%m%dT%H%M%SZ"
CATALOGUE = {"public.exercises", "public.exercise_translations", "public.curated_foods"}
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


def older_copies(folder, new_file):
    """Our own copies other than the new one. Any other file is left alone."""
    return sorted(file for file in folder.iterdir() if NAME.match(file.name) and file.name != new_file.name)


def row_count(tables):
    """Rows that people made. The catalogue is most of the database and would hide a loss."""
    return sum(len(rows) for name, rows in tables.items() if name not in CATALOGUE)


def replace_old(folder, new_file, new_rows):
    """Delete the older copies. Returns the ones that were kept because the new copy is suspiciously small."""
    kept = []
    for file in older_copies(folder, new_file):
        with gzip.open(file, "rt", encoding="utf-8") as old:
            if new_rows * 2 < row_count(json.load(old)["tables"]):
                kept.append(file)
                continue
        file.unlink()
    return kept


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
    (folder / ".gitignore").write_text("*\n")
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
    parser.add_argument("--folder", type=Path, required=True)
    options = parser.parse_args()
    now = datetime.now(timezone.utc)
    try:
        tables = [row["name"] for row in query(options.project_ref, LIST_TABLES)]
        data = checked(query(options.project_ref, snapshot_sql(tables)), tables)
        file = save(options.folder, f"atrox-{now.strftime(STAMP)}.json.gz", {"taken_at": now.isoformat(), "tables": data})
        kept = replace_old(options.folder, file, row_count(data))
    except (OSError, RuntimeError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        print(f"{now.isoformat()} NO BACKUP: {error}", file=sys.stderr)
        return 1
    size = file.stat().st_size // 1024
    print(f"{now.isoformat()} saved {file.name}: {len(data)} tables, {row_count(data)} rows of people, {size} KB")
    if kept:
        names = ", ".join(old.name for old in kept)
        print(f"{now.isoformat()} LOOK: far fewer rows than before, kept {names}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

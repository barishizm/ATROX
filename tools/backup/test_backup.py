"""The parts of backup.py that work without a server: what is deleted, what counts as complete, and how files are written."""
import json
import stat
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import backup

NOW = datetime(2027, 1, 31, 12, tzinfo=timezone.utc)


def row(name, data, count=None):
    return {"name": name, "n": len(data) if count is None else count, "data": json.dumps(data)}


class BackupTests(unittest.TestCase):
    def test_only_own_files_older_than_30_days_expire(self):
        old, edge, new = (f"atrox-{day}T120000Z.json.gz" for day in ("20261231", "20270101", "20270130"))
        others = ["notes.txt", "atrox-20200101T120000Z.json.gz.part", "copy-of-" + old]
        self.assertEqual(backup.expired([old, edge, new, *others], NOW), [old])

    def test_complete_answer_is_accepted(self):
        rows = [row(name, [{"id": 1}]) for name in backup.MUST_HAVE]
        self.assertEqual(set(backup.checked(rows, [])), backup.MUST_HAVE)

    def test_missing_accounts_are_refused(self):
        rows = [row(name, []) for name in backup.MUST_HAVE - {"auth.users"}]
        with self.assertRaisesRegex(ValueError, "auth.users"):
            backup.checked(rows, [])

    def test_too_few_rows_are_refused(self):
        rows = [row(name, [{"id": 1}], count=2 if name == "public.sets" else 1) for name in backup.MUST_HAVE]
        with self.assertRaisesRegex(ValueError, "public.sets"):
            backup.checked(rows, [])

    def test_notices_around_the_answer_are_ignored(self):
        self.assertEqual(backup.rows_of('note\n{"rows": [{"n": 1}]}\nA new version is available'), [{"n": 1}])

    def test_names_are_quoted(self):
        self.assertEqual(backup.quoted('public.we"ird'), '"public"."we""ird"')

    def test_file_is_private_and_leaves_no_part(self):
        with tempfile.TemporaryDirectory() as root:
            folder = Path(root) / "copies"
            file = backup.save(folder, "a.json.gz", {"tables": {"x": [{"ağırlık": 82.5}]}})
            self.assertEqual(stat.S_IMODE(file.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(folder.stat().st_mode), 0o700)
            self.assertEqual([p.name for p in folder.iterdir()], ["a.json.gz"])


if __name__ == "__main__":
    unittest.main()

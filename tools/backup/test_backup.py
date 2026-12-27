"""The parts of backup.py that work without a server: what is deleted, what counts as complete, and how files are written."""
import gzip
import json
import stat
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import backup

OLD, NEW = "atrox-20261220T120000Z.json.gz", "atrox-20261227T120000Z.json.gz"


def row(name, data, count=None):
    return {"name": name, "n": len(data) if count is None else count, "data": json.dumps(data)}


class BackupTests(unittest.TestCase):
    def folder_with_old_copy(self, rows):
        folder = Path(self.enterContext(tempfile.TemporaryDirectory()))
        with gzip.open(folder / OLD, "wt") as file:
            catalogue = [{"id": n} for n in range(1000)]
            json.dump({"tables": {"public.sets": catalogue[:rows], "public.exercises": catalogue}}, file)
        for name in (NEW, "notes.txt", "copy-of-" + OLD):
            (folder / name).write_text("")
        return folder

    def test_a_new_copy_replaces_only_our_old_one(self):
        folder = self.folder_with_old_copy(rows=10)
        self.assertEqual(backup.replace_old(folder, folder / NEW, new_rows=5), [])
        self.assertEqual({p.name for p in folder.iterdir()}, {NEW, "notes.txt", "copy-of-" + OLD})

    def test_the_old_copy_stays_when_most_rows_are_gone(self):
        folder = self.folder_with_old_copy(rows=10)
        self.assertEqual(backup.replace_old(folder, folder / NEW, new_rows=4), [folder / OLD])
        self.assertTrue((folder / OLD).exists())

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
            self.assertEqual({p.name for p in folder.iterdir()}, {"a.json.gz", ".gitignore"})
            self.assertEqual((folder / ".gitignore").read_text(), "*\n")


if __name__ == "__main__":
    unittest.main()

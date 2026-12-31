#!/usr/bin/env python3
"""Tests for testflight.py (run: python3 tools/release/test_testflight.py)."""
import base64
import json
import unittest

import testflight as release


def key(role="anon", ref=release.PRODUCTION):
    payload = base64.urlsafe_b64encode(json.dumps({"role": role, "ref": ref}).encode()).decode().rstrip("=")
    return f"head.{payload}.sign"


def info(**changes):
    data = {"AppEnvironment": "production", "CFBundleIdentifier": release.BUNDLE_ID, "CFBundleVersion": "29",
            "SupabaseURL": f"https://{release.PRODUCTION}.supabase.co", "SupabaseAnonKey": key(),
            "GIDClientID": "1-a.apps.googleusercontent.com", "GIDServerClientID": "1-b.apps.googleusercontent.com"}
    return data | changes


class PlistTests(unittest.TestCase):
    def test_a_production_build_passes(self):
        self.assertEqual(release.plist_problems(info(), "29"), [])

    def test_a_build_without_secrets_is_refused(self):
        bare = info(SupabaseURL="", SupabaseAnonKey="", GIDClientID="PLACEHOLDER.apps.googleusercontent.com")
        self.assertEqual(len(release.plist_problems(bare, "29")), 3)

    def test_the_staging_server_is_refused(self):
        staging = info(SupabaseURL=f"https://{release.STAGING}.supabase.co", SupabaseAnonKey=key(ref=release.STAGING))
        self.assertEqual(len(release.plist_problems(staging, "29")), 2)

    def test_a_secret_key_is_refused(self):
        self.assertTrue(release.plist_problems(info(SupabaseAnonKey=key(role="service_role")), "29"))

    def test_an_old_archive_is_refused(self):
        self.assertTrue(release.plist_problems(info(), "30"))


class ServerTests(unittest.TestCase):
    def test_tables_are_read_from_the_swift_file(self):
        names = release.sync_tables((release.ROOT / release.SYNC_TABLES).read_text())
        self.assertIn("workout_exercises", names)
        self.assertIn("sets", names)
        self.assertEqual(len(names), len(set(names)))

    def test_a_refused_visitor_is_fine_but_a_missing_table_or_column_is_not(self):
        self.assertIsNone(release.table_problem("sets", 200, "[]"))
        self.assertIsNone(release.table_problem("sets", 401, '{"code":"42501"}'))
        self.assertTrue(release.table_problem("sets", 401, '{"message":"Invalid API key"}'))
        self.assertTrue(release.table_problem("sets", 404, '{"code":"PGRST205"}'))
        self.assertTrue(release.table_problem("sets", 400, '{"code":"42703"}'))
        self.assertTrue(release.table_problem("sets", 0, "timed out"))

    def test_migrations_must_match_both_ways(self):
        self.assertEqual(release.migration_problems(["1", "2"], ["2", "1"]), [])
        self.assertEqual(len(release.migration_problems(["1", "2"], ["2", "3"])), 2)


if __name__ == "__main__":
    unittest.main()

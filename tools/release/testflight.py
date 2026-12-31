#!/usr/bin/env python3
"""Build the Release app and send it to TestFlight, but only when it talks to a healthy production server.

Usage, from the repository root:
  python3 tools/release/testflight.py check                 # production server only
  python3 tools/release/testflight.py archive --out <dir>   # check, build, check the archive
  python3 tools/release/testflight.py upload --out <dir>    # check archive and server again, then upload

Exit code 1 and no upload when anything is wrong. The checks read; nothing on the server is changed.
Needs `ios/Config/Secrets.xcconfig` (copied from the main checkout when a worktree lacks it), the signed-in `supabase` CLI
and an Apple account in Xcode.
"""

import argparse
import base64
import json
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PRODUCTION = "wafbrnsfxrwknczgkjkh"
STAGING = "yjcfdntilceqndkwiwdn"
BUNDLE_ID = "com.barishizm.atrox"
TEAM = "5222NFFPX7"
SECRETS = Path("ios/Config/Secrets.xcconfig")
SYNC_TABLES = Path("ios/Packages/DataKit/Sources/DataKit/Sync/SyncTable.swift")


def jwt_payload(key):
    try:
        part = key.split(".")[1]
        return json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))
    except (IndexError, ValueError):
        return {}


def plist_problems(info, build):
    """What is wrong with the Info.plist of a built app; empty when it is a production build."""
    problems = []
    expected = {"AppEnvironment": "production", "CFBundleIdentifier": BUNDLE_ID, "CFBundleVersion": build,
                "SupabaseURL": f"https://{PRODUCTION}.supabase.co"}
    for name, value in expected.items():
        if info.get(name) != value:
            problems.append(f"{name} is {info.get(name)!r}, expected {value!r}")
    payload = jwt_payload(info.get("SupabaseAnonKey") or "")
    if payload.get("role") != "anon" or payload.get("ref") != PRODUCTION:
        problems.append("SupabaseAnonKey is not the public key of production")
    for name in ("GIDClientID", "GIDServerClientID"):
        value = info.get(name) or ""
        if not re.fullmatch(r"\d+-\w+\.apps\.googleusercontent\.com", value):
            problems.append(f"{name} is missing or a placeholder")
    return problems


def sync_tables(source):
    """Server names of the `SyncTable` cases in the Swift file."""
    cases = re.findall(r'^    case (\w+)(?: = "(\w+)")?$', source, re.MULTILINE)
    return [server or name for name, server in cases]


def table_problem(name, status, body):
    """RLS and grants may refuse a visitor without an account (401, 403); a missing table or column may not pass."""
    if status == 200 or (status in (401, 403) and '"42501"' in body):
        return None
    return f"table {name}: HTTP {status} {body[:160]}"


def migration_problems(local, remote):
    problems = [f"migration {v} is not on production" for v in sorted(set(local) - set(remote))]
    return problems + [f"production has migration {v}, this checkout does not" for v in sorted(set(remote) - set(local))]


def fetch(url, key, method="GET"):
    request = urllib.request.Request(url, method=method, headers={"apikey": key})
    for attempt in (1, 2):
        try:
            with urllib.request.urlopen(request, timeout=15) as response:
                return response.status, response.read().decode(errors="replace")
        except urllib.error.HTTPError as error:
            if error.code < 500 or attempt == 2:
                return error.code, error.read().decode(errors="replace")
        except OSError as error:
            if attempt == 2:
                return 0, str(error)


def remote_migrations():
    sql = "select version from supabase_migrations.schema_migrations"
    done = subprocess.run(["supabase", "db", "query", "--linked", "--project-ref", PRODUCTION, "--output", "json", sql],
                          cwd=ROOT, capture_output=True, text=True, timeout=120)
    found = re.findall(r'"version":\s*"(\d{14})"', done.stdout)
    if done.returncode != 0 or not found:
        raise RuntimeError(f"cannot read the migrations of production: {(done.stderr or done.stdout)[-300:]}")
    return found


def server_problems(key):
    base = f"https://{PRODUCTION}.supabase.co"
    tables = {name: "id" for name in sync_tables((ROOT / SYNC_TABLES).read_text())}
    if not tables:
        return ["no tables found in SyncTable.swift"]
    # Columns that came after their tables (ServerSchema.swift).
    tables["profiles"] = "id,focus_muscles,training_days"
    tables["sets"] = "id,duration_seconds"
    functions = sorted(p.parent.name for p in (ROOT / "supabase/functions").glob("*/index.ts"))
    local = [p.name[:14] for p in (ROOT / "supabase/migrations").glob("*.sql")]

    def auth():
        status, body = fetch(f"{base}/auth/v1/health", key)
        return None if status == 200 else f"sign-in service: HTTP {status} {body[:160]}"

    def catalog():
        status, body = fetch(f"{base}/rest/v1/catalog_versions?select=version&limit=1", key)
        return None if status == 200 and '"version"' in body else f"catalogue: HTTP {status} {body[:160]}"

    def table(name):
        return table_problem(name, *fetch(f"{base}/rest/v1/{name}?select={tables[name]}&limit=1", key))

    def function(name):
        status, body = fetch(f"{base}/functions/v1/{name}", key, "OPTIONS")
        return f"function {name}: HTTP {status} {body[:160]}" if status in (0, 404) or status >= 500 else None

    def migrations():
        try:
            return migration_problems(local, remote_migrations())
        except (RuntimeError, OSError, subprocess.TimeoutExpired) as error:
            return [str(error)]

    with ThreadPoolExecutor(8) as pool:
        schema = pool.submit(migrations)
        jobs = [pool.submit(auth), pool.submit(catalog)]
        jobs += [pool.submit(table, name) for name in tables] + [pool.submit(function, name) for name in functions]
        problems = [job.result() for job in jobs]
        problems = [p for p in problems if p] + schema.result()
    print(f"Server: sign-in, catalogue, {len(tables)} tables, {len(functions)} functions, {len(local)} migrations looked at")
    return problems


def production_key():
    """The Release key from Secrets.xcconfig."""
    match = re.search(r"^SUPABASE_ANON_KEY\[config=Release\]\s*=\s*(\S+)", (ROOT / SECRETS).read_text(), re.MULTILINE)
    return match.group(1) if match else ""


def ensure_secrets():
    """A new worktree has no Secrets.xcconfig, and Xcode would build an app without a server, silently."""
    if (ROOT / SECRETS).exists():
        return
    common = subprocess.check_output(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=ROOT, text=True)
    source = Path(common.strip()).parent / SECRETS
    if not source.exists():
        stop([f"{SECRETS} is missing here and in the main checkout"])
    shutil.copy(source, ROOT / SECRETS)
    print(f"Copied {SECRETS} from the main checkout")


def build_number():
    return re.search(r"^CURRENT_PROJECT_VERSION = (\d+)", (ROOT / "ios/Config/Base.xcconfig").read_text(), re.MULTILINE).group(1)


def archived_app(out):
    apps = list((out / "ATROX.xcarchive/Products/Applications").glob("*.app"))
    if len(apps) != 1:
        stop([f"no app in {out / 'ATROX.xcarchive'}"])
    return apps[0]


def check_archive(out):
    app = archived_app(out)
    info = plistlib.loads((app / "Info.plist").read_bytes())
    problems = plist_problems(info, build_number())
    if any(STAGING.encode() in f.read_bytes() for f in app.rglob("*") if f.is_file()):
        problems.append("the app names the staging server")
    # The key the app carries, not the one in the settings file.
    stop(problems or server_problems(info["SupabaseAnonKey"]))
    print(f"Archive: build {info['CFBundleVersion']}, production server")


def stop(problems):
    if problems:
        print("STOPPED, nothing was uploaded:\n" + "\n".join(f"- {p}" for p in problems))
        sys.exit(1)


def run(command, log):
    print(f"$ {' '.join(command[:2])} … (log: {log})", flush=True)
    with open(log, "w") as file:
        code = subprocess.run(command, cwd=ROOT / "ios", stdout=file, stderr=subprocess.STDOUT).returncode
    if code:
        lines = [line for line in Path(log).read_text(errors="replace").splitlines() if "error" in line.lower()]
        stop([f"exit code {code}", *lines[-15:]])


def archive(out):
    out.mkdir(parents=True, exist_ok=True)
    if (out / "ATROX.xcarchive").exists():
        stop([f"{out} already holds an archive; choose an empty folder"])
    run(["xcodegen", "generate"], out / "xcodegen.log")
    run(["xcodebuild", "archive", "-project", "ATROX.xcodeproj", "-scheme", "ATROX", "-configuration", "Release",
         "-destination", "generic/platform=iOS", "-archivePath", str(out / "ATROX.xcarchive"), "-allowProvisioningUpdates"],
        out / "archive.log")
    check_archive(out)


def upload(out):
    check_archive(out)
    options = {"method": "app-store-connect", "destination": "upload", "teamID": TEAM, "signingStyle": "automatic",
               "manageAppVersionAndBuildNumber": False}
    with tempfile.NamedTemporaryFile(suffix=".plist") as file:
        file.write(plistlib.dumps(options))
        file.flush()
        run(["xcodebuild", "-exportArchive", "-archivePath", str(out / "ATROX.xcarchive"), "-exportOptionsPlist", file.name,
             "-exportPath", str(out / "export"), "-allowProvisioningUpdates"], out / "upload.log")
    print(f"Build {build_number()} uploaded; Apple processes it before it shows in TestFlight")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("step", choices=["check", "archive", "upload"])
    parser.add_argument("--out", type=Path, help="folder for the archive and the logs, outside the repository")
    args = parser.parse_args()
    if args.step != "check" and not args.out:
        parser.error("--out is needed")
    ensure_secrets()
    if args.step == "upload":
        upload(args.out.resolve())
        return
    stop(server_problems(production_key()))
    print("Production is ready")
    if args.step == "archive":
        archive(args.out.resolve())


if __name__ == "__main__":
    main()

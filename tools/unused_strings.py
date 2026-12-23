#!/usr/bin/env python3
"""Keys of the app's String Catalogs that no source file names: python3 tools/unused_strings.py

A key built at run time ("goal.name.\\(id)") counts as used when a literal in the sources matches its fixed parts, so the list
is short on purpose: what it prints is really not named anywhere (sources, widgets, packages, tests, server functions)."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOLE = "\u0001"


def swift_literals(text):
    """String literals of a source file, every interpolation replaced by HOLE; literals inside interpolations count too."""
    found, i, n = [], 0, len(text)

    def read(i):
        out = []
        while i < n:
            c = text[i]
            if c == "\\" and text[i + 1:i + 2] == "(":
                depth, i = 1, i + 2
                while i < n and depth:
                    if text[i] == '"':
                        i = read(i + 1)
                        continue
                    depth += {"(": 1, ")": -1}.get(text[i], 0)
                    i += 1
                out.append(HOLE)
            elif c == "\\":
                out.append(text[i:i + 2])
                i += 2
            elif c in '"\n':
                found.append("".join(out))
                return i + 1
            else:
                out.append(c)
                i += 1
        return i

    while i < n:
        if text.startswith("//", i):
            i = text.find("\n", i) if "\n" in text[i:] else n
        elif text[i] == '"':
            i = read(i + 1)
        else:
            i += 1
    return found


def literals():
    found = set()
    for folder in ("ios/App", "ios/Shared", "ios/Widgets", "ios/Packages", "ios/Tests", "supabase"):
        for path in (ROOT / folder).rglob("*"):
            if ".build" in path.parts or path.suffix not in (".swift", ".ts", ".json", ".plist", ".sql"):
                continue
            text = path.read_text(encoding="utf-8", errors="ignore")
            if path.suffix == ".swift":
                found.update(swift_literals(text))
            elif len(text) < 2_000_000:
                found.update(re.findall(r'["\']([^"\'\n]+)["\']', text))
    return found


def main():
    plain, patterns = set(), []
    for literal in literals():
        if re.fullmatch(r"[A-Za-z0-9_.]+\.", literal):  # "goal.name." + id
            patterns.append(re.compile(re.escape(literal) + ".+"))
        elif re.fullmatch(r"\.[A-Za-z0-9_.]+", literal):  # key + ".detail"
            patterns.append(re.compile(".+" + re.escape(literal) + r"\Z"))
        elif HOLE in literal:
            fixed = literal.split(HOLE)
            # "\(a).\(b)" would match everything.
            if len(max(fixed, key=len)) >= 3 and re.search(r"[a-z]", "".join(fixed)):
                patterns.append(re.compile(".+".join(re.escape(part) for part in fixed) + r"\Z"))
        else:
            plain.add(literal)
    unused = []
    for path in sorted((ROOT / "ios").rglob("*.xcstrings")):
        if ".build" in path.parts or path.name in ("InfoPlist.xcstrings", "AppShortcuts.xcstrings"):
            continue
        for key in json.loads(path.read_text(encoding="utf-8"))["strings"]:
            # "social.unfollow.confirm %@" is written "social.unfollow.confirm \(name)" in the sources.
            sample = re.sub(r"%(?:\d+\$)?(?:@|lld|ld|d|f|\.\d+f|lf)", "\u0002", key)
            if key in plain or any(p.match(sample) for p in patterns):
                continue
            unused.append(f"{path.relative_to(ROOT)}: {key}")
    print("\n".join(unused))
    print(f"{len(unused)} unused key(s)", file=sys.stderr)


if __name__ == "__main__":
    main()

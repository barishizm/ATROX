#!/usr/bin/env python3
"""Add or change String Catalog entries without disturbing Xcode's formatting.

    strings.py set KEY "English" "Türkçe" [KEY EN TR ...]
    strings.py plural KEY "one EN" "other EN" "one TR" "other TR"
    strings.py get SUBSTRING        strings.py rm KEY...
"""
import json, sys
from pathlib import Path
PATH = Path(__file__).resolve().parents[2] / "ios/App/Resources/Localizable.xcstrings"

def dump(d):
    return json.dumps(d, ensure_ascii=False, indent=2, separators=(",", " : "))

def unit(v): return {"stringUnit": {"state": "translated", "value": v}}

raw = PATH.read_text(encoding="utf-8")
data = json.loads(raw)
strings = data["strings"]
tail = "\n" if raw.endswith("\n") else ""
assert dump(data) + tail == raw or "--force" in sys.argv, "catalog format differs from what this script writes"
args = [a for a in sys.argv[1:] if a != "--force"]
cmd, args = args[0], args[1:]
if cmd == "get":
    for k, v in strings.items():
        if args[0].lower() in k.lower() or args[0].lower() in json.dumps(v, ensure_ascii=False).lower():
            print(k, "|", *(f"{l}: {json.dumps(x.get('stringUnit', {}).get('value') or x, ensure_ascii=False)}" for l, x in v.get("localizations", {}).items()))
    sys.exit()
if cmd == "set":
    for k, en, tr in zip(args[::3], args[1::3], args[2::3]):
        strings[k] = {**strings.get(k, {}), "localizations": {"en": unit(en), "tr": unit(tr)}}
elif cmd == "plural":
    k, e1, e2, t1, t2 = args
    strings[k] = {**strings.get(k, {}), "localizations": {l: {"variations": {"plural": {"one": unit(a), "other": unit(b)}}} for l, a, b in (("en", e1, e2), ("tr", t1, t2))}}
elif cmd == "rm":
    for k in args: strings.pop(k)
order = list(json.loads(raw)["strings"])
new = [k for k in strings if k not in order]
import bisect
keys = [k for k in order if k in strings]
low = [k.lower() for k in keys]
for k in sorted(new, key=str.lower):
    i = bisect.bisect(low, k.lower()); keys.insert(i, k); low.insert(i, k.lower())
data["strings"] = {k: strings[k] for k in keys}
PATH.write_text(dump(data) + tail, encoding="utf-8")
print("ok", len(keys))

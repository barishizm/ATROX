"""Applies a table of texts to the app's String Catalog: copy.py FILE.tsv [FILE.tsv ...]
One text per line: KEY <tab> English <tab> Turkish; "one||other" gives plural forms. Says which old texts a test still names."""
import json
import re
import subprocess
import sys

sys.path.insert(0, "tools")
from check_localization import compatible  # noqa: E402

PATH = "ios/App/Resources/Localizable.xcstrings"
catalog = json.load(open(PATH)); strings = catalog["strings"]


def values(node):
    if "stringUnit" in node: return [node["stringUnit"]["value"]]
    return [v for group in node.get("variations", {}).values() for x in group.values() for v in values(x)]


def unit(value):
    if "||" in value:
        one, other = value.split("||")
        return {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}
    return {"stringUnit": {"state": "translated", "value": value}}


old, before, after = {}, 0, 0
for line in (l for path in sys.argv[1:] for l in open(path) if l.strip()):
    key, en, tr = line.rstrip("\n").replace("\\n", "\n").split("\t")
    if key not in strings: sys.exit(f"no such key: {key}")
    was = strings[key]["localizations"]
    if "variations" in was["en"] and "||" not in en: sys.exit(f"{key}: has plural forms, write one||other")
    for lang, new in (("en", en), ("tr", tr)):
        for a, b in ((values(was[lang])[-1], new.split("||")[-1]), (en.split("||")[-1], tr.split("||")[-1])):
            if not compatible(a, b): sys.exit(f"{key} [{lang}]: other placeholders: {a!r} -> {b!r}")
        before += len(values(was[lang])[-1]); after += len(new.split("||")[-1])
    if len(en) > len(values(was["en"])[-1]) * (2 if "||" in en else 1): print("longer:", key)
    old[key] = values(was["en"]) + values(was["tr"])
    strings[key] = {**strings[key], "localizations": {"en": unit(en), "tr": unit(tr)}}
open(PATH, "w").write(json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : ")))
tests = subprocess.run(["grep", "-rhoE", '"[^"]{6,}"', "ios/Tests", *[f"ios/Packages/{p}/Tests" for p in ("CoachKit", "DataKit", "DesignSystem", "StrengthKit")],
                        "--include=*.swift"], capture_output=True, text=True).stdout.split("\n")
named = {re.sub(r"\\\([^)]*\)", "", t.strip('"')) for t in tests}
for key, texts in old.items():
    for text in texts:
        if text in named or any(len(n) > 14 and n in text for n in named): print("in a test:", key, "|", text)
print(f"{len(old)} texts, {before} -> {after} characters")

"""Adds or changes texts in the app's String Catalog, both languages at once:
strings.py KEY EN TR [KEY EN TR ...]   or   strings.py --remove KEY [KEY ...]
A text written "one||other" gets plural forms."""
import json
import sys

PATH = "ios/App/Resources/Localizable.xcstrings"
catalog = json.load(open(PATH)); strings = catalog["strings"]; args = sys.argv[1:]
if args[0] == "--remove":
    for key in args[1:]: del strings[key]
else:
    assert len(args) % 3 == 0, __doc__
    for key, en, tr in zip(args[::3], args[1::3], args[2::3]):
        def unit(value):
            if "||" in value:
                one, other = value.split("||")
                return {"variations": {"plural": {"one": unit(one), "other": unit(other)}}}
            return {"stringUnit": {"state": "translated", "value": value}}
        strings[key] = {"extractionState": "manual", "localizations": {"en": unit(en), "tr": unit(tr)}}
open(PATH, "w").write(json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : ")))

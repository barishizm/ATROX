#!/usr/bin/env python3
"""Builds the bundled recipe catalog (ios/App/Resources/recipes.v1.json) from tools/recipes/.

Per-serving calories and macros are computed from ingredient grams and per-100 g reference values
(USDA FoodData Central, SR Legacy); diet tags are derived from the ingredients' animal flags.

    python3 tools/recipes/build_recipes.py           # write the catalog
    python3 tools/recipes/build_recipes.py --check   # exit 1 if the committed catalog is stale
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).parent
ROOT = HERE.parent.parent
RECIPES = HERE / "recipes.json"
INGREDIENTS = HERE / "ingredients.json"
OUTPUT = ROOT / "ios/App/Resources/recipes.v1.json"

LANGUAGES = ("tr", "en")
TEXT_FIELDS = ("name", "summary", "steps")
DIFFICULTIES = ("easy", "medium", "hard")
COURSES = ("breakfast", "soup", "main", "side", "bowl")
WAITS = (None, "marinate", "overnight")
MEAT_OR_FISH = {"meat", "fish"}
# Kitchen units an ingredient's cooking amount may use (RecipeUnit in DataKit). Grams stay the nutrition source.
UNITS = ("g", "kg", "ml", "l", "piece", "clove", "bunch", "can", "stalk", "sheet", "leaf", "fillet", "pack", "cm")
# Hand-typed label rows whose kcal differ from 4P + 4C + 9F by more than this share (and 10 kcal) are typos.
# SR Legacy rows are read from the USDA tables and use food-specific energy factors, so they are not checked.
ENERGY_TOLERANCE = 0.10


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def time_band(minutes):
    return "quick" if minutes <= 15 else "medium" if minutes <= 45 else "relaxed"


def per_serving(recipe, ingredients):
    totals = {"kcal": 0.0, "protein_g": 0.0, "carbs_g": 0.0, "fat_g": 0.0}
    grams = 0.0
    for item in recipe["ingredients"]:
        values = ingredients[item["id"]]["per100g"]
        grams += item["grams"]
        for key in totals:
            totals[key] += values[key] * item["grams"] / 100
    n = recipe["servings"]
    result = {key: round(value / n, 1) for key, value in totals.items()}
    result["kcal"] = round(totals["kcal"] / n)
    result["grams"] = round(grams / n)
    return result


def derive_diet(recipe, ingredients):
    flags = set()
    for item in recipe["ingredients"]:
        flags.update(ingredients[item["id"]]["animal"])
    if flags & MEAT_OR_FISH:
        return "anything"
    return "vegetarian" if flags else "vegan"


def _energy_errors(ingredients):
    errors = []
    for row in ingredients.values():
        if row["source"] != "label":
            continue
        v = row["per100g"]
        atwater = 4 * v["protein_g"] + 4 * v["carbs_g"] + 9 * v["fat_g"]
        if abs(atwater - v["kcal"]) > max(10, ENERGY_TOLERANCE * v["kcal"]):
            errors.append(f"ingredient {row['id']}: energy {v['kcal']} kcal vs {atwater:.0f} from macros")
    return errors


def _unit_errors(rid, item):
    unit, amount = item.get("unit"), item.get("amount")
    if unit is None and amount is None:
        return []
    if unit not in UNITS:
        return [f"{rid}: ingredient {item['id']} unit {unit!r}"]
    if not isinstance(amount, (int, float)) or amount <= 0:
        return [f"{rid}: ingredient {item['id']} amount {amount!r}"]
    if unit == "g" and amount != item["grams"]:
        return [f"{rid}: ingredient {item['id']} amount {amount} g differs from grams {item['grams']}"]
    return []


def validate(recipes, ingredients):
    errors, seen = [], set()
    used = {item["id"] for r in recipes for item in r["ingredients"]}
    errors += _energy_errors({k: v for k, v in ingredients.items() if k in used})
    for r in recipes:
        rid = r.get("id", "?")
        if rid in seen:
            errors.append(f"{rid}: duplicate id")
        seen.add(rid)
        if r.get("difficulty") not in DIFFICULTIES:
            errors.append(f"{rid}: difficulty {r.get('difficulty')!r}")
        if r.get("course") not in COURSES:
            errors.append(f"{rid}: course {r.get('course')!r}")
        if r.get("wait") not in WAITS:
            errors.append(f"{rid}: wait {r.get('wait')!r}")
        if not isinstance(r.get("servings"), int) or r["servings"] < 1:
            errors.append(f"{rid}: servings")
        for item in r.get("ingredients", []):
            if item["id"] not in ingredients:
                errors.append(f"{rid}: unknown ingredient {item['id']}")
            for field in ("note", "detail"):
                for lang in LANGUAGES:
                    if item.get(field) is not None and not item[field].get(lang):
                        errors.append(f"{rid}: ingredient {item['id']} {field} missing {lang}")
            errors += _unit_errors(rid, item)
        for lang in LANGUAGES:
            t = r.get("translations", {}).get(lang)
            if t is None:
                errors.append(f"{rid}: missing {lang} translation")
                continue
            for field in TEXT_FIELDS:
                if not t.get(field):
                    errors.append(f"{rid}: {lang} {field} missing")
    return errors


def build(recipes_path=RECIPES, ingredients_path=INGREDIENTS):
    ingredients = {row["id"]: row for row in load(ingredients_path)}
    recipes = load(recipes_path)
    errors = validate(recipes, ingredients)
    if errors:
        raise SystemExit("recipe catalog invalid:\n  " + "\n  ".join(errors))
    out = []
    for r in recipes:
        r = dict(r)
        r["diet"] = derive_diet(r, ingredients)
        r["per_serving"] = per_serving(r, ingredients)
        r["ingredients"] = [dict(item, name=ingredients[item["id"]]["name"]) for item in r["ingredients"]]
        out.append(r)
    return {"format": "atrox.recipes", "version": 1, "recipes": out}


def render(catalog):
    return json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def main(argv):
    text = render(build())
    if "--check" in argv:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != text:
            print(f"{OUTPUT.relative_to(ROOT)} is stale: run python3 tools/recipes/build_recipes.py")
            return 1
        print("recipe catalog up to date")
        return 0
    OUTPUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUTPUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

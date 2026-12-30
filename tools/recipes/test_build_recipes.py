import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import build_recipes as b  # noqa: E402


def ing(id_, kcal, p, c, f, animal=(), source="sr_legacy"):
    return {"id": id_, "fdc_id": 1, "source": source,
            "per100g": {"kcal": kcal, "protein_g": p, "carbs_g": c, "fat_g": f},
            "animal": list(animal), "name": {"tr": id_, "en": id_}}


INGREDIENTS = {i["id"]: i for i in [
    ing("egg", 143, 12.6, 0.7, 9.5, ["egg"]),
    ing("olive_oil", 884, 0, 0, 100),
    ing("tomato", 18, 0.9, 3.9, 0.2),
    ing("honey", 304, 0.3, 82.4, 0, ["honey"]),
    ing("salmon", 208, 20.4, 0, 13.4, ["fish"]),
]}


def text():
    return {"name": "N", "summary": "S", "steps": ["one"], "tip": None}


def recipe(id_="r", ingredients=None, servings=2):
    return {"id": id_, "cuisine": "TR", "course": "main", "difficulty": "easy", "active_minutes": 15, "wait": None,
            "servings": servings, "ingredients": ingredients or [{"id": "tomato", "grams": 100, "note": None}],
            "translations": {"tr": text(), "en": text()}}


class BuildTests(unittest.TestCase):
    def test_per_serving_divides_by_servings(self):
        r = recipe(ingredients=[{"id": "egg", "grams": 200, "note": None}, {"id": "olive_oil", "grams": 10, "note": None}])
        s = b.per_serving(r, INGREDIENTS)
        self.assertEqual(s["kcal"], 187)
        self.assertEqual(s["protein_g"], 12.6)
        self.assertEqual(s["fat_g"], 14.5)
        self.assertEqual(s["grams"], 105)

    def diet(self, *ids):
        return b.derive_diet(recipe(ingredients=[{"id": i, "grams": 10, "note": None} for i in ids]), INGREDIENTS)

    def test_honey_makes_vegetarian(self):
        self.assertEqual(self.diet("tomato", "honey"), "vegetarian")

    def test_egg_makes_vegetarian(self):
        self.assertEqual(self.diet("egg"), "vegetarian")

    def test_fish_makes_anything(self):
        self.assertEqual(self.diet("egg", "salmon"), "anything")

    def test_plants_only_vegan(self):
        self.assertEqual(self.diet("tomato", "olive_oil"), "vegan")

    def unit_errors(self, **fields):
        item = dict({"id": "tomato", "grams": 100, "note": None}, **fields)
        return b.validate([recipe(ingredients=[item])], INGREDIENTS)

    def test_units_are_optional(self):
        self.assertEqual(self.unit_errors(), [])

    def test_known_unit_with_positive_amount_passes(self):
        self.assertEqual(self.unit_errors(amount=2, unit="piece", detail={"tr": "orta boy", "en": "medium"}), [])
        self.assertEqual(self.unit_errors(amount=100, unit="g"), [])

    def test_unknown_unit_fails(self):
        self.assertTrue(self.unit_errors(amount=2, unit="smidgen"))

    def test_unit_needs_positive_amount(self):
        self.assertTrue(self.unit_errors(amount=0, unit="piece"))
        self.assertTrue(self.unit_errors(unit="piece"))

    def test_gram_amount_must_match_grams(self):
        self.assertTrue(self.unit_errors(amount=90, unit="g"))

    def test_detail_needs_both_languages(self):
        self.assertTrue(self.unit_errors(amount=1, unit="piece", detail={"en": "medium"}))

    def test_time_band_edges(self):
        self.assertEqual([b.time_band(m) for m in (15, 16, 45, 46)], ["quick", "medium", "medium", "relaxed"])

    def test_validate_flags_unknown_ingredient(self):
        errors = b.validate([recipe(ingredients=[{"id": "unicorn", "grams": 1, "note": None}])], INGREDIENTS)
        self.assertTrue(any("unicorn" in e for e in errors))

    def test_validate_flags_missing_translation(self):
        r = recipe()
        del r["translations"]["en"]["steps"]
        self.assertTrue(any("en" in e and "steps" in e for e in b.validate([r], INGREDIENTS)))

    def test_validate_flags_duplicate_id(self):
        self.assertTrue(any("duplicate" in e for e in b.validate([recipe("a"), recipe("a")], INGREDIENTS)))

    def test_validate_flags_energy_mismatch(self):
        bad = dict(INGREDIENTS, tomato=ing("tomato", 90, 0.9, 3.9, 0.2, source="label"))
        self.assertTrue(any("tomato" in e and "energy" in e for e in b.validate([recipe()], bad)))

    def test_usda_rows_are_trusted_despite_fibre(self):
        # SR Legacy uses food-specific energy factors (e.g. ground cumin 375 kcal vs 449 by 4/4/9).
        usda = dict(INGREDIENTS, tomato=ing("tomato", 375, 17.8, 44.2, 22.3))
        self.assertEqual(b.validate([recipe()], usda), [])

    def test_valid_recipe_has_no_errors(self):
        self.assertEqual(b.validate([recipe()], INGREDIENTS), [])


class CatalogTests(unittest.TestCase):
    """Checks the real recipe sources and the committed catalog."""

    @classmethod
    def setUpClass(cls):
        cls.catalog = b.build()
        cls.recipes = cls.catalog["recipes"]

    def test_catalog_has_50_unique_recipes(self):
        self.assertEqual(len({r["id"] for r in self.recipes}), 50)
        self.assertEqual(len(self.recipes), 50)

    def test_every_recipe_has_a_photo_and_its_prompt(self):
        prompts = b.load(b.HERE / "photo_prompts.json")
        for r in self.recipes:
            self.assertTrue((b.OUTPUT.parent / f"recipe-{r['id']}.jpg").exists(), r["id"])
            self.assertIn(r["id"], prompts)

    def test_every_cuisine_has_a_name_in_both_languages(self):
        strings = b.load(b.OUTPUT.parent / "Localizable.xcstrings")["strings"]
        for code in {r["cuisine"] for r in self.recipes}:
            names = strings.get(f"nutrition.recipes.cuisine.{code}", {}).get("localizations", {})
            for lang in b.LANGUAGES:
                self.assertTrue(names.get(lang, {}).get("stringUnit", {}).get("value"), f"{code}/{lang}")

    def test_twelve_turkish(self):
        self.assertEqual(sum(r["cuisine"] == "TR" for r in self.recipes), 12)

    def test_every_quiz_cell_has_three_matches(self):
        diets = {"anything": {"anything", "vegetarian", "vegan"}, "vegetarian": {"vegetarian", "vegan"}, "vegan": {"vegan"}}
        bands = ["quick", "medium", "relaxed"]
        for diet, allowed in diets.items():
            for skill in b.DIFFICULTIES:
                for band in bands:
                    matches = [r for r in self.recipes if r["diet"] in allowed
                               and b.DIFFICULTIES.index(r["difficulty"]) <= b.DIFFICULTIES.index(skill)
                               and bands.index(b.time_band(r["active_minutes"])) <= bands.index(band)]
                    self.assertGreaterEqual(len(matches), 3, f"{diet}/{skill}/{band}")

    def test_committed_json_matches_build(self):
        self.assertEqual(b.OUTPUT.read_text(encoding="utf-8"), b.render(self.catalog))


if __name__ == "__main__":
    unittest.main()

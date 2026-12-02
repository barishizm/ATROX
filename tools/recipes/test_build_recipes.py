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


if __name__ == "__main__":
    unittest.main()

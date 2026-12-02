# Draft: per-100 g reference values (USDA SR Legacy / FDC, raw unless noted) and the 25 recipes in grams.
# kcal, protein, carbs, fat per 100 g
DB = {
    "egg": (143, 12.6, 0.7, 9.5),
    "tomato": (18, 0.9, 3.9, 0.2),
    "green_pepper": (20, 0.9, 4.6, 0.2),
    "red_pepper": (31, 1.0, 6.0, 0.3),
    "onion": (40, 1.1, 9.3, 0.1),
    "spring_onion": (32, 1.8, 7.3, 0.2),
    "garlic": (149, 6.4, 33.1, 0.5),
    "olive_oil": (884, 0, 0, 100),
    "sesame_oil": (884, 0, 0, 100),
    "butter": (717, 0.9, 0.1, 81.1),
    "yogurt_whole": (61, 3.5, 4.7, 3.3),
    "greek_yogurt_2": (73, 10.0, 3.9, 1.9),
    "red_lentil": (358, 23.9, 63.1, 2.2),
    "carrot": (41, 0.9, 9.6, 0.2),
    "potato": (77, 2.0, 17.5, 0.1),
    "chicken_breast": (120, 22.5, 0, 2.6),
    "chicken_thigh": (121, 19.7, 0, 4.1),
    "bulgur": (342, 12.3, 75.9, 1.3),
    "navy_bean_dry": (337, 22.3, 60.8, 1.5),
    "white_bean_canned": (114, 7.3, 21.0, 0.3),   # drained
    "beef_lean_ground": (176, 20.0, 0, 10.0),     # 90/10
    "beef_round": (128, 23.2, 0, 3.4),            # top round, lean
    "tomato_paste": (82, 4.3, 18.9, 0.5),
    "tomato_canned": (32, 1.6, 7.3, 0.3),
    "green_beans": (31, 1.8, 7.0, 0.2),
    "parsley": (36, 3.0, 6.3, 0.8),
    "lemon_juice": (22, 0.4, 6.9, 0.2),
    "cucumber": (15, 0.7, 3.6, 0.1),
    "lettuce": (15, 1.4, 2.9, 0.2),
    "walnut": (654, 15.2, 13.7, 65.2),
    "sea_bass": (97, 18.4, 0, 2.0),
    "zucchini": (17, 1.2, 3.1, 0.3),
    "spinach": (23, 2.9, 3.6, 0.4),
    "chickpea_canned": (139, 7.0, 22.5, 2.0),     # drained
    "chickpea_dry": (378, 20.5, 62.9, 6.0),
    "flour_ww": (340, 13.2, 72.0, 2.5),
    "flour_ap": (364, 10.3, 76.3, 1.0),
    "oats": (379, 13.2, 67.7, 6.5),
    "soy_milk": (33, 2.9, 1.7, 1.6),
    "chia": (486, 16.5, 42.1, 30.7),
    "peanut_butter": (597, 22.2, 22.3, 51.4),
    "banana": (89, 1.1, 22.8, 0.3),
    "blueberry": (57, 0.7, 14.5, 0.3),
    "strawberry": (32, 0.7, 7.7, 0.3),
    "honey": (304, 0.3, 82.4, 0),
    "almond": (579, 21.2, 21.6, 49.9),
    "salmon": (208, 20.4, 0, 13.4),
    "brown_rice": (370, 7.9, 77.2, 2.9),
    "white_rice": (365, 7.1, 80.0, 0.7),
    "soy_sauce": (53, 8.1, 4.9, 0.6),
    "ginger": (80, 1.8, 17.8, 0.8),
    "edamame": (121, 11.9, 8.9, 5.2),
    "avocado": (160, 2.0, 8.5, 14.7),
    "black_bean_canned": (91, 6.0, 16.6, 0.3),    # drained
    "corn": (86, 3.3, 19.0, 1.4),
    "pasta_ww": (348, 14.6, 72.2, 1.4),
    "turkey_93": (150, 18.7, 0, 8.3),
    "fish_sauce": (35, 5.1, 3.6, 0),
    "chili": (40, 1.9, 8.8, 0.4),
    "broccoli": (34, 2.8, 6.6, 0.4),
    "tofu_firm": (144, 17.3, 2.8, 8.7),
    "bean_sprouts": (30, 3.0, 5.9, 0.2),
    "mushroom": (22, 3.1, 3.3, 0.3),
    "gochujang": (225, 4.5, 45.0, 2.5),           # label average, not SR Legacy
    "quinoa": (368, 14.1, 64.2, 6.1),
    "shrimp": (85, 20.1, 0, 0.5),
    "rice_paper": (340, 5.5, 79.0, 0.5),          # label average
    "rice_noodle": (364, 6.0, 80.2, 0.6),
    "dried_apricot": (241, 3.4, 62.6, 0.5),
    "couscous_ww": (376, 12.8, 77.4, 0.6),
    "tahini": (595, 17.0, 21.2, 53.8),
    "cumin": (375, 17.8, 44.2, 22.3),
    "vinegar": (18, 0, 0.04, 0),
}

# id, cuisine, difficulty (easy|medium|hard), active minutes, wait (None|"marinate"|"overnight"), diet, servings, ingredients
R = [
 ("menemen", "TR", "easy", 15, None, "vegetarian", 2, {"egg": 200, "tomato": 300, "green_pepper": 120, "olive_oil": 10}),
 ("cilbir", "TR", "medium", 15, None, "vegetarian", 2, {"egg": 200, "greek_yogurt_2": 250, "garlic": 5, "butter": 10}),
 ("mercimek_corbasi", "TR", "easy", 35, None, "vegan", 4, {"red_lentil": 250, "onion": 100, "carrot": 100, "potato": 100, "tomato_paste": 15, "olive_oil": 20, "lemon_juice": 30}),
 ("kisir", "TR", "easy", 20, None, "vegan", 4, {"bulgur": 200, "chickpea_canned": 200, "tomato_paste": 30, "tomato": 200, "cucumber": 150, "spring_onion": 50, "parsley": 50, "lemon_juice": 40, "olive_oil": 25}),
 ("piyaz", "TR", "easy", 15, None, "vegan", 2, {"white_bean_canned": 400, "onion": 80, "parsley": 30, "tomato": 150, "olive_oil": 15, "vinegar": 15, "lemon_juice": 15}),
 ("zeytinyagli_taze_fasulye", "TR", "easy", 45, None, "vegan", 4, {"green_beans": 700, "onion": 150, "tomato": 300, "garlic": 10, "olive_oil": 40}),
 ("nohutlu_ispanak", "TR", "easy", 30, None, "vegan", 3, {"spinach": 500, "chickpea_canned": 400, "onion": 120, "tomato_paste": 20, "olive_oil": 20, "white_rice": 30}),
 ("tavuk_sis_bulgur", "TR", "medium", 40, "marinate", "anything", 2, {"chicken_breast": 400, "greek_yogurt_2": 60, "tomato_paste": 10, "olive_oil": 15, "green_pepper": 100, "onion": 80, "bulgur": 140, "tomato": 100}),
 ("firinda_levrek", "TR", "easy", 40, None, "anything", 2, {"sea_bass": 400, "potato": 300, "zucchini": 200, "tomato": 150, "lemon_juice": 20, "olive_oil": 15}),
 ("izmir_kofte", "TR", "medium", 70, None, "anything", 4, {"beef_lean_ground": 500, "onion": 100, "egg": 50, "potato": 500, "green_pepper": 200, "tomato": 300, "tomato_paste": 30, "olive_oil": 15}),
 ("etli_kuru_fasulye", "TR", "medium", 100, "overnight", "anything", 4, {"navy_bean_dry": 300, "beef_round": 300, "onion": 150, "tomato_paste": 30, "olive_oil": 15, "tomato": 150}),
 ("manti", "TR", "hard", 120, None, "anything", 4, {"flour_ap": 300, "egg": 50, "beef_lean_ground": 300, "onion": 100, "greek_yogurt_2": 400, "garlic": 8, "butter": 15}),
 ("overnight_oats", "INT", "easy", 5, "overnight", "vegan", 1, {"oats": 60, "soy_milk": 200, "chia": 15, "peanut_butter": 15, "banana": 60, "blueberry": 60}),
 ("greek_yogurt_bowl", "GR", "easy", 5, None, "vegetarian", 1, {"greek_yogurt_2": 250, "strawberry": 100, "walnut": 15, "oats": 30, "honey": 10}),
 ("salmon_teriyaki_bowl", "JP", "medium", 30, None, "anything", 2, {"salmon": 300, "brown_rice": 140, "soy_sauce": 30, "honey": 15, "ginger": 10, "edamame": 120, "cucumber": 150, "avocado": 80}),
 ("burrito_bowl", "MX", "easy", 30, None, "anything", 2, {"chicken_breast": 300, "brown_rice": 120, "black_bean_canned": 240, "corn": 120, "tomato": 150, "avocado": 100, "lemon_juice": 20, "olive_oil": 10}),
 ("chana_masala", "IN", "medium", 35, None, "vegan", 3, {"chickpea_canned": 500, "onion": 150, "tomato_canned": 400, "garlic": 10, "ginger": 15, "olive_oil": 20, "cumin": 5, "spinach": 100, "brown_rice": 150}),
 ("chicken_tagine", "MA", "medium", 75, None, "anything", 4, {"chicken_thigh": 700, "onion": 200, "carrot": 200, "chickpea_canned": 240, "tomato_canned": 400, "dried_apricot": 60, "olive_oil": 20, "couscous_ww": 240}),
 ("turkey_bolognese", "IT", "easy", 35, None, "anything", 4, {"pasta_ww": 320, "turkey_93": 500, "onion": 120, "carrot": 100, "tomato_canned": 600, "garlic": 10, "olive_oil": 15}),
 ("pad_krapow", "TH", "easy", 15, None, "anything", 2, {"chicken_breast": 350, "garlic": 15, "chili": 10, "green_beans": 100, "soy_sauce": 15, "fish_sauce": 10, "olive_oil": 10, "white_rice": 140, "egg": 100}),
 ("bibimbap", "KR", "hard", 60, None, "anything", 2, {"beef_round": 250, "white_rice": 140, "spinach": 150, "bean_sprouts": 100, "carrot": 100, "mushroom": 100, "egg": 100, "gochujang": 30, "sesame_oil": 10, "soy_sauce": 15}),
 ("quinoa_black_bean_salad", "PE", "easy", 25, None, "vegan", 3, {"quinoa": 180, "black_bean_canned": 240, "red_pepper": 150, "corn": 120, "spring_onion": 40, "lemon_juice": 40, "olive_oil": 20, "avocado": 100}),
 ("shrimp_spring_rolls", "VN", "medium", 30, None, "anything", 2, {"shrimp": 250, "rice_paper": 60, "rice_noodle": 60, "lettuce": 80, "carrot": 80, "cucumber": 100, "peanut_butter": 20, "soy_sauce": 10}),
 ("tofu_broccoli", "CN", "easy", 15, None, "vegan", 2, {"tofu_firm": 400, "broccoli": 300, "garlic": 10, "ginger": 10, "soy_sauce": 25, "sesame_oil": 10, "brown_rice": 120}),
 ("baked_falafel_bowl", "LB", "medium", 60, "overnight", "vegan", 3, {"chickpea_dry": 250, "onion": 80, "parsley": 40, "garlic": 10, "cumin": 5, "olive_oil": 20, "tahini": 30, "lemon_juice": 20, "tomato": 200, "cucumber": 200, "bulgur": 120}),
]

def bucket(m): return "quick" if m <= 15 else ("medium" if m <= 45 else "relaxed")
rank = {"easy": 0, "medium": 1, "hard": 2}
for rid, c, d, m, w, diet, s, ing in R:
    k = p = cb = f = 0
    for i, g in ing.items():
        v = DB[i]; k += v[0]*g/100; p += v[1]*g/100; cb += v[2]*g/100; f += v[3]*g/100
    k, p, cb, f = k/s, p/s, cb/s, f/s
    print(f"{rid:26} {c:3} {d:6} {m:4} {bucket(m):7} {w or '':9} {diet:10} {k:5.0f} kcal P{p:5.1f} C{cb:5.1f} F{f:5.1f}  P%{p*4/k*100:3.0f}")

print("\nCoverage (diet x skill x time): matches")
diets = {"anything": {"anything", "vegetarian", "vegan"}, "vegetarian": {"vegetarian", "vegan"}, "vegan": {"vegan"}}
for diet in diets:
    for sk in ["easy", "medium", "hard"]:
        row = []
        for t in ["quick", "medium", "relaxed"]:
            tr = ["quick", "medium", "relaxed"].index(t)
            n = sum(1 for r in R if r[5] in diets[diet] and rank[r[2]] <= rank[sk] and ["quick", "medium", "relaxed"].index(bucket(r[3])) <= tr)
            row.append(n)
        print(diet, sk, row)

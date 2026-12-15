# tools/

Yardımcı betikler: egzersiz kataloğu üretimi ve görsel işleme. Uygulama çalışma zamanına dahil değildir.

## Recipe photos

`ios/App/Resources/recipe-<id>.jpg` files are AI-generated (Higgsfield, GPT Image 2.6, 1168×880) from the
prompts in `recipes/photo_prompts.json`; no third-party stock photos are used. To regenerate one, combine the
recipe's prompt with `_style`, generate a 4:3 JPEG, and save it re-encoded at quality 82.

The meal icons in `ios/App/Resources/Assets.xcassets/Meal{Breakfast,Lunch,Dinner,Snack}.imageset` are also
AI-generated (Higgsfield, GPT Image 2.6, medium quality, transparent background, 1024×1024): a coffee mug, a bowl of
penne, a bowl of salad and a red apple, each prompted as a "soft 3D icon, matte felt texture like a plush toy". The
output is cropped to its alpha bounds with 4% padding and saved at 72 px (@2x) and 108 px (@3x).

The water cup icons in `ios/App/Resources/Assets.xcassets/Water{Tea,Glass,Large,Jug}.imageset` are made the same way:
a Turkish tea glass on a saucer, a short glass of water, a tall glass of water with an ice cube and a glass water jug.

## Anatomy figure

The rendered muscle figure on the Analysis tab comes from BodyParts3D (CC BY 4.0) through the Blender pipeline in
`anatomy/`. See `anatomy/README.md`.

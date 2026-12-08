# tools/

Yardımcı betikler: egzersiz kataloğu üretimi ve görsel işleme. Uygulama çalışma zamanına dahil değildir.

## Recipe photos

`ios/App/Resources/recipe-<id>.jpg` files are AI-generated (Higgsfield, GPT Image 2.6, 1168×880) from the
prompts in `recipes/photo_prompts.json`; no third-party stock photos are used. To regenerate one, combine the
recipe's prompt with `_style`, generate a 4:3 JPEG, and save it re-encoded at quality 82.

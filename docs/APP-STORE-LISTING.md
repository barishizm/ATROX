# App Store listing (draft, 2026-12-23)

Other apps are named only in the description, where it says which files can be read, not in the name, subtitle, keywords or
promotional text (guideline 2.3.7).

Rules followed (sources in RESEARCH.md): name and subtitle 30 characters, keywords 100, promotional text 170; no prices, no
health claims, no word repeated between name, subtitle and keywords; the first sentence carries the description; what needs
Pro is said. Character counts are checked by `tools/autopilot/check_listing.py`.

## English

**Name:** ATROX: Gym Log & Strength
**Subtitle:** Know how strong you really are
**Keywords:** workout,tracker,lifting,weight,1rm,planner,rest,timer,superset,progress,muscle,routine,barbell,coach
**Promotional text:** Bring the training you logged elsewhere as a CSV file and see your Strength Score, records and progress worked out from it.

**Description:**

Log your sets in one tap and see where your strength stands among lifters of your sex, age and body weight.

LOGGING
• Sets start from your next target once an exercise has history, with last time next to them
• One tap completes a set and starts the rest
• The rest screen shows the next set and the plates to load for it
• Supersets take turns, with the rest after the round
• Finish a set from the Lock Screen, without unlocking
• Plate calculator, warm-up sets and widgets
• Logging works offline, and without an account

YOUR STRENGTH SCORE
• Your first score at setup, from one lift you already know
• A score from 0 to 100 for your main lifts, the muscles they train and overall
• What each level takes in kilograms or pounds
• Worked out on your iPhone, with how sure it is

PROGRESS
• Set a goal for a lift and watch the distance close
• Your month and your year as a short story to look back on
• Share cards for a workout, a record or your score
• Estimated 1RM, volume, records and a muscle map
• A note when a lift has stopped moving for weeks

YOUR DATA IS YOURS
• Import from Strong and Hevy, export as CSV
• Workouts, programs and history are free and unlimited

ALSO INSIDE
• Program templates and your own programs
• Food diary, barcode scanner, water and recipes
• An AI coach that has read your log; your program changes only when you say yes

The coach, food analysis and friends need a free account. The rest does not.

ATROX Pro is an optional subscription. It adds more coach messages, a forecast of each lift with the reasons behind a
plateau, the date a goal is likely to be reached, more reference groups and share styles, the full insight history and food
photo analysis.

The Strength Score is an estimate for training, not a medical measurement. Ask a doctor before you start a new program if
you have a health condition.

Terms of Use: https://atrox.online/terms
Privacy Policy: https://atrox.online/privacy

## Türkçe

**Ad:** ATROX: Antrenman Takibi
**Alt başlık:** Gerçekte ne kadar güçlüsün?
**Anahtar kelimeler:** gym,spor,salon,fitness,program,ağırlık,set,tekrar,1rm,kas,sayaç,dinlenme,koç,kalori,güç,rekor
**Tanıtım metni:** Başka uygulamadaki geçmişini CSV olarak getir; Güç Skorun, rekorların ve gelişimin ondan hesaplansın.

**Açıklama:**

Setlerini tek dokunuşla kaydet, gücünün senin cinsiyetin, yaşın ve kilondaki ağırlık çalışanlar arasında nerede olduğunu gör.

KAYIT
• Geçmişi olan harekette setler sıradaki hedefinle başlar, geçen seferki yanında durur
• Tek dokunuş seti bitirir ve dinlenmeyi başlatır
• Dinlenme ekranı sıradaki seti ve takacağın plakaları gösterir
• Süpersette sıra eşe geçer, dinlenme tur bitince gelir
• Seti kilit ekranından, telefonu açmadan bitir
• Plaka hesabı, ısınma setleri ve widget'lar
• Kayıt internetsiz ve hesapsız çalışır

GÜÇ SKORUN
• İlk skorun kurulumda, bildiğin tek bir hareketten
• Ana hareketlerin, çalıştırdıkları kaslar ve genel için 0–100 arası skor
• Her seviye için kaç kilo gerektiği
• iPhone'unda hesaplanır, ne kadar emin olduğunu da söyler

GELİŞİM
• Bir harekete hedef koy, aradaki farkın kapandığını gör
• Ayın ve yılın, dönüp bakacağın kısa bir hikâye olarak
• Antrenmanın, rekorun ya da skorun için paylaşım kartları
• Tahmini 1TM, hacim, rekorlar ve kas haritası
• Bir hareket haftalardır ilerlemiyorsa haber verir

VERİN SENİN
• Strong ve Hevy'den aktar, CSV olarak al
• Antrenman, program ve geçmiş ücretsiz ve sınırsız

AYRICA
• Hazır programlar ve kendi programların
• Yemek günlüğü, barkod okuyucu, su ve tarifler
• Kaydını okumuş AI koç; programın yalnızca sen onaylayınca değişir

Koç, yemek analizi ve arkadaşlar için ücretsiz hesap gerekir. Gerisi için gerekmez.

ATROX Pro isteğe bağlı bir aboneliktir: daha çok koç mesajı, her hareket için gelişim tahmini ve durmanın nedenleri, hedefe
varmanın tahmini tarihi, daha çok referans grubu ve paylaşım stili, tüm içgörü geçmişi ve yemek fotoğrafı analizi ekler.

Güç Skoru antrenman için bir tahmindir, tıbbi ölçüm değildir. Bir sağlık sorunun varsa yeni programa başlamadan önce doktoruna
danış.

Kullanım Koşulları: https://atrox.online/terms
Gizlilik Politikası: https://atrox.online/privacy

## What's new

Not asked for with the first version.

## Screenshots

Taken again on 2026-12-27 with the white design. Ready to upload: `docs/yayin/magaza/en` and `docs/yayin/magaza/tr`, 8 each: 1320 × 2868 for
"iPhone with Dynamic Island (large display)" and, in `6.3/`, 1206 × 2622 for "(medium display)", the one App Store Connect requires. Made from the running app with made-up training (guideline 2.3.9):
`tools/store/shoot.sh RAW` and `python3 tools/store/compose.py RAW docs/yayin/magaza`.

| | Shows | EN | TR |
|---|---|---|---|
| 1 | Strength Score and muscle map | Know how strong you really are | Gerçekte ne kadar güçlüsün? |
| 2 | Live workout, rest running | One tap per set | Set başına tek dokunuş |
| 3 | Records and score after a workout | Every workout adds up | Her antrenman sayılır |
| 4 | What each level takes | See what the next level takes | Bir sonraki seviye kaç kilo? |
| 5 | Coach | A coach that has read your log | Kayıtlarını okuyan bir koç |
| 6 | Exercise history | Watch every lift move | Her hareketin gelişimini gör |
| 7 | Food diary | Food and water, same place | Yemek ve su aynı yerde |
| 8 | Today | Open it and start lifting | Aç ve başla |

## App preview

`docs/yayin/video/preview-en.mp4` and `preview-tr.mp4`: 20 s, 886 × 1920, 30 fps, H.264, silent stereo track. On the owner's Mac
only (not in Git); made again with `tools/store/preview.py`. Only the app on screen, no hands, no people filmed.
Poster frame: 3 s (the lit muscle map).

Both films show the app before the redesign of 26 December: do not upload them. A preview is optional; the first version goes out without one.

## Review notes (paste into App Store Connect)

```
No sign-in is needed: choose "Continue without an account" on the first screen. Logging, the Strength Score, programs,
history, import, the food diary and buying ATROX Pro all work without an account. The coach, food analysis and friends need one;
please use the demo account given above.

AI: the coach and food analysis send data to DeepSeek only after a consent screen that names DeepSeek and lists what is sent.
Consent can be withdrawn in Settings > AI Coach and in the nutrition menu. The coach's suggestions change a program only after the user taps Apply.

Apple Health is optional and asked for only when the user turns it on. It reads height, body weight, active energy, date of
birth and sex to fill in the profile, and writes workouts, body weight and water. Health data is never used for advertising.
Weigh-ins from Health reach the AI coach only after the consent screen, which names them.

Subscription: ATROX Pro, monthly or yearly, the yearly one with a 7-day free trial. Price, length, renewal and links to the
terms and the privacy policy are on the purchase screen, with Restore Purchases.

Account deletion: Profile > Settings > Delete my account. Everything on the server is removed.
Report and block: open a person's profile, then the menu at the top right.
Import can be tried with any CSV file from Strong or Hevy: Settings > Import workouts.
```

A demo account has to be created by the owner and entered in App Store Connect (BLOCKED X3).

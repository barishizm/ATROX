# Örnek profil skorları (P057)

Üretim: `python -m gymml.scoring_run profiles`. Her hareket için 2 oturum (3 ve 10 gün önce), aynı set, RIR 1.
Referans grubu: salon (varsayılan); çapa hareketlerde yarışmacı referansı da verilir. Skor 1–99, bant = ±1
belirsizlik (kalibrasyon bandı ⊕ oran τ). Seviye anahtarları uygulamada yerelleştirilir.

## Erkek yeni başlayan (cinsiyet M, 30 yaş, 80 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 60 kg × 5 | 27 | 16–40 | medium | developing | 1 |
| barbell-bench-press-medium-grip | 50 kg × 5 | 17 | 9–28 | medium | beginner | 1 |
| barbell-deadlift | 80 kg × 5 | 27 | 16–40 | medium | developing | 1 |
| standing-military-press | 30 kg × 5 | 23 | 7–49 | medium | developing | 1 |
| bent-over-barbell-row | 40 kg × 8 | 38 | 10–74 | low | developing | 13 |
| pullups | 0 kg × 3 | 45 | 14–80 | low | intermediate | 18 |
| dumbbell-bench-press | 18 kg × 8 | 20 | 6–44 | medium | beginner | 1 |
| barbell-curl | 25 kg × 8 | 37 | 10–74 | low | developing | 13 |
| leg-press | 40 kg × 10 | 39 | 10–76 | low | developing | 13 |
| pushups | 15 tekrar | 32 | 1–99 | low | developing | 32 |

Kas grupları: chest 18, quadriceps 27, hamstrings 26, lats 36, shoulders 21, biceps 38, triceps 19

**Genel Güç Skoru: 23** (developing; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Erkek orta (cinsiyet M, 30 yaş, 80 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 120 kg × 5 | 82 | 71–90 | medium | expert | 7 |
| barbell-bench-press-medium-grip | 90 kg × 5 | 79 | 67–88 | medium | advanced | 14 |
| barbell-deadlift | 150 kg × 5 | 84 | 74–92 | medium | expert | 9 |
| standing-military-press | 55 kg × 5 | 77 | 52–93 | medium | advanced | 24 |
| bent-over-barbell-row | 75 kg × 8 | 74 | 37–95 | low | advanced | 45 |
| pullups | 10 kg × 6 | 57 | 22–88 | low | intermediate | 27 |
| dumbbell-bench-press | 32 kg × 8 | 66 | 39–87 | medium | advanced | 15 |
| barbell-curl | 40 kg × 8 | 61 | 25–90 | low | advanced | 31 |
| leg-press | 100 kg × 10 | 67 | 29–93 | low | advanced | 35 |
| pushups | 35 tekrar | 80 | 1–99 | low | expert | 80 |

Kas grupları: chest 77, quadriceps 83, hamstrings 84, lats 72, shoulders 78, biceps 64, triceps 78

**Genel Güç Skoru: 82** (expert; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Erkek ileri (cinsiyet M, 30 yaş, 85 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 180 kg × 3 | 99 | 98–99 | medium | elite | 52 |
| barbell-bench-press-medium-grip | 130 kg × 3 | 98 | 96–99 | medium | elite | 65 |
| barbell-deadlift | 220 kg × 3 | 99 | 99–99 | medium | elite | 67 |
| standing-military-press | 80 kg × 3 | 97 | 87–99 | medium | elite | 67 |
| bent-over-barbell-row | 100 kg × 6 | 86 | 54–98 | low | expert | 62 |
| pullups | 30 kg × 5 | 69 | 32–93 | low | advanced | 38 |
| dumbbell-bench-press | 45 kg × 8 | 94 | 80–99 | medium | expert | 55 |
| barbell-curl | 55 kg × 6 | 77 | 41–96 | low | advanced | 48 |
| leg-press | 160 kg × 8 | 88 | 57–99 | low | expert | 64 |
| pushups | 55 tekrar | 80 | 1–99 | low | expert | 80 |

Kas grupları: chest 96, quadriceps 99, hamstrings 99, lats 92, shoulders 97, biceps 79, triceps 97

**Genel Güç Skoru: 99** (elite; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Kadın yeni başlayan (cinsiyet F, 30 yaş, 62 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 35 kg × 5 | 24 | 14–36 | medium | developing | 1 |
| barbell-bench-press-medium-grip | 25 kg × 5 | 21 | 12–33 | medium | developing | 1 |
| barbell-deadlift | 50 kg × 5 | 38 | 25–52 | medium | developing | 1 |
| standing-military-press | 17.5 kg × 5 | 38 | 19–60 | medium | developing | 3 |
| bent-over-barbell-row | 25 kg × 8 | 53 | 21–83 | low | intermediate | 21 |
| pullups | 0 kg × 1 | 75 | 42–94 | low | advanced | 44 |
| dumbbell-bench-press | 8 kg × 8 | 13 | 5–29 | medium | beginner | 1 |
| barbell-curl | 12 kg × 8 | 34 | 10–68 | low | developing | 9 |
| leg-press | 30 kg × 10 | 40 | 11–75 | low | developing | 13 |
| pushups | 5 tekrar | 20 | 1–99 | low | developing | 20 |

Kas grupları: chest 15, quadriceps 28, hamstrings 30, lats 61, shoulders 27, biceps 47, triceps 20

**Genel Güç Skoru: 33** (developing; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Kadın orta (cinsiyet F, 30 yaş, 62 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 70 kg × 5 | 75 | 63–85 | medium | advanced | 10 |
| barbell-bench-press-medium-grip | 45 kg × 5 | 81 | 70–89 | medium | expert | 28 |
| barbell-deadlift | 95 kg × 5 | 91 | 83–95 | medium | expert | 17 |
| standing-military-press | 30 kg × 5 | 88 | 72–96 | medium | expert | 49 |
| bent-over-barbell-row | 40 kg × 8 | 83 | 54–97 | low | expert | 58 |
| pullups | 0 kg × 3 | 78 | 47–95 | low | advanced | 50 |
| dumbbell-bench-press | 16 kg × 8 | 73 | 52–88 | medium | advanced | 24 |
| barbell-curl | 20 kg × 8 | 68 | 34–91 | low | advanced | 36 |
| leg-press | 60 kg × 10 | 69 | 33–93 | low | advanced | 37 |
| pushups | 18 tekrar | 54 | 1–99 | low | intermediate | 54 |

Kas grupları: chest 75, quadriceps 81, hamstrings 85, lats 86, shoulders 84, biceps 76, triceps 80

**Genel Güç Skoru: 87** (expert; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Kadın ileri (cinsiyet F, 30 yaş, 62 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 115 kg × 3 | 99 | 97–99 | medium | elite | 78 |
| barbell-bench-press-medium-grip | 70 kg × 3 | 99 | 97–99 | medium | elite | 87 |
| barbell-deadlift | 145 kg × 3 | 99 | 99–99 | medium | elite | 87 |
| standing-military-press | 45 kg × 3 | 99 | 95–99 | medium | elite | 89 |
| bent-over-barbell-row | 60 kg × 6 | 95 | 78–99 | low | elite | 82 |
| pullups | 10 kg × 5 | 89 | 64–98 | low | expert | 68 |
| dumbbell-bench-press | 25 kg × 8 | 97 | 92–99 | medium | elite | 82 |
| barbell-curl | 30 kg × 6 | 88 | 62–98 | low | expert | 66 |
| leg-press | 100 kg × 8 | 91 | 66–99 | low | expert | 72 |
| pushups | 35 tekrar | 80 | 1–99 | low | expert | 80 |

Kas grupları: chest 98, quadriceps 99, hamstrings 99, lats 98, shoulders 98, biceps 92, triceps 98

**Genel Güç Skoru: 99** (elite; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Cinsiyet belirtilmemiş orta (cinsiyet —, 30 yaş, 72 kg)

| hareket | set | salon skoru | bant | güven | seviye | yarışmacı skoru |
|---|---|---|---|---|---|---|
| barbell-full-squat | 95 kg × 5 | 78 | 67–87 | medium | advanced | 18 |
| barbell-bench-press-medium-grip | 65 kg × 5 | 72 | 63–80 | medium | advanced | 39 |
| barbell-deadlift | 120 kg × 5 | 81 | 73–88 | medium | expert | 23 |
| standing-military-press | 42.5 kg × 5 | 77 | 61–90 | medium | advanced | 47 |
| bent-over-barbell-row | 55 kg × 8 | 75 | 47–93 | low | advanced | 52 |
| pullups | 0 kg × 5 | 66 | 36–89 | low | advanced | 40 |
| dumbbell-bench-press | 22 kg × 8 | 64 | 46–81 | medium | advanced | 30 |
| barbell-curl | 30 kg × 8 | 68 | 38–90 | low | advanced | 42 |
| leg-press | 80 kg × 10 | 70 | 34–93 | low | advanced | 40 |
| pushups | 25 tekrar | 71 | 1–99 | low | advanced | 71 |

Kas grupları: chest 71, quadriceps 79, hamstrings 80, lats 75, shoulders 75, biceps 70, triceps 73

**Genel Güç Skoru: 80** (expert; kalıplar: horizontal_push, vertical_push, horizontal_pull, vertical_pull, squat, hip_hinge)

## Notlar

- Birleştirme §8 formülüyle: korelasyon 1'den küçükken eşit skorların birleşimi aynı yönde daha uçtur
  (r = 0.6 iken iki 60 → ≈ 61; 50 her zaman 50). Bu yüzden kas grubu/genel skor tek tek hareket
  skorlarının ortalamasından biraz daha uçta çıkar. Prompt'taki "eşit iki skorun birleşimi aynı skor"
  özelliği yalnızca r = 1'de birebir sağlanır; gösterim kararı kullanıcıda.
- C sınıfı oranlar yarışmacı ölçeğinde (s ≈ 0.2) uç skoru engeller; salon referansında yayılım κ ≈ 1.95 kat
  geniş olduğundan τ = 0.4 büzülmesi zayıflar ve C sınıfı bir hareket 95'i aşabilir (ör. çok ağır askeri pres).
  P056'nın `tau_c_min` hesabı yarışmacı yayılımına göre yapılmıştı; salon için gözden geçirilmeli.
- `reps_only` (şınav) normları en fazla 80. yüzdeliğe kadar tablolu; bant 1–99 (düşük güven).


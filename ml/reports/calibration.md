# P055 — Nüfus kalibrasyonu raporu

> Otomatik üretildi: `make calibrate` (`gymml.calibration.run`). Elle düzenlemeyin; metin değişiklikleri `run.py` içindeki şablona yapılır.

## Özet

- **Salon referansı belirsizlik bandı:** tipik kullanıcılarda medyan **±13.8** yüzdelik puan (en kötü ±18.5).
- **Genel nüfus referansı:** medyan ±21.5, en kötü ±22.9 puan — çapası az ve dağınık; salon referansından belirgin şekilde daha belirsiz.
- Dokümandaki ±8–12 tahmini bu ölçümle değiştirildi (`docs/03-ML-MODEL.md` §5.3).
- Yarışmacı referansı: `p053-winner-A` (P057'den itibaren varsayılan P053 kazananı Spline-LMS; `--reference opl` ampirik OPL referansını kullanır). "OPL tümü" senaryosu ampirik tested+untested referansıyla karşılaştırır.
- BMI düzeltmesi: **kapalı** (aşağıda).

## Model

Yer-ölçek (§5.1): `m_g = m_c − δ_g`, `s_g = κ_g · s_c`, skor `Φ((z_c + δ / s_c) / κ)`. `z_c`, yarışmacı modelinin kendi dağılımındaki z'dir (`Φ⁻¹(F(y))`), uygulamadakiyle aynı. 23.12.2026'ya kadar kestirim `z_c = (ln kg − m_c) / s_c` varsayıyordu; yarışmacı dağılımının alt kuyruğu log-normalden uzun olduğu için uygulamadaki yüzdelikler yayımlananlardan sapıyordu (D35). Parametrizasyon:

```
δ_g(cinsiyet, kaldırış, bant) = D_g(cinsiyet) + L(cinsiyet, kaldırış) + A_g(cinsiyet, bant)
κ_salon(cinsiyet), κ_genel
```

- `L` bench için 0 ve iki nüfusta ortak (genel nüfusta deadlift çapası yok; kaldırışlar arası fark salon havuzundan öğrenilir).
- `A` referans bantta (20-39) 0. Salon yaş ofsetleri GymStreak ve Strength Level yaş tablolarının ortalamasından, genel nüfusunkiler NHANES el kavrama ve Cooper bantlarından gelir. Uygulama verisi 54 yaşta biter; 60 yaş üstünde Strength Level'ın düşüşü sürdürülür.
- Tahmin parametrelerde doğrusal → ağırlıklı en küçük kareler; ağırlık = reliability / √(kaynağın satır sayısı); nominal çapa hatası σ₀ = 0.05 log. Zayıf önseller: A ~ N(0, 0.5²), κ ~ N(1, 1²), D, L ~ N(0, 2²) — yalnızca çapası olmayan hücreleri tanımlı tutar.
- Yaşa göreli çapa (VA'sı olmayan satır): aynı kaynak/cinsiyet/kaldırış/yüzdeliğin 20-39 satırına log farkı, yarışmacının aynı farkıyla karşılaştırılır. El kavrama gücü için yarışmacı farkı üç kaldırışın ortalamasıdır (varsayım: genel nüfusta kaldırış gücü yaşla el kavrama gücüyle aynı oranda düşer).
- `age_band = all` olan tablolar (Strength Level vücut ağırlığı tabloları) 20-39 kabul edilir.

## Salon referansı: eşit oylu kaynak havuzu (D71)

Kullanıcının salondaki yüzdeliği, her kaynağın aynı cinsiyet, kaldırış ve kilo için verdiği yüzdeliklerin düz ortalamasıdır (`pool.py`). δ ve κ bu ortalamanın kilo ağındaki yüzdeliklerine kestirilir. Uygulama satırları: `ml/data/gym_apps.csv`.

| Kaynak | Ne ölçüyor | Kullanım koşulu |
|---|---|---|
| [GymStreak](https://www.gymstreak.com/research/how-lifters-train/b5_strength_standards.csv) | en iyi 1–10 tekrarlık set, son 12 ay, Epley; kilo ve yaş tabloları (149 299 kişilik çalışma, bench 11 953 kişi) | CC BY 4.0 |
| [SmartWorkout](https://smartworkout.app/en/tools/strength-standards) | son 90 günün en iyi e1RM'i, altı formülün ortalaması; yalnızca alıntılanan birkaç nokta | lisans belirtilmemiş |
| [Gravitus](https://gravitus.com/strength-standards/) | tüm zamanların en iyi seti, Brzycki; kilo tabloları | atıfla kullanım |
| [Arvo](https://arvo.guru/research/how-arvo-users-train-2026) | vücut ağırlığının katı, yalnızca erkek (bench n=89, squat n=53) | lisans belirtilmemiş |
| [Lift5x5](https://lift5x5.app/state-of-5x5) | vücut ağırlığını 5 tekrar kaldıranların payı, squat | lisans belirtilmemiş |
| Strength Level | kullanıcıların girdiği kaldırışlar, `anchors.csv` | birkaç nokta |
| Laboratuvar kohortları | ölçülmüş 1RM, tek tek küçük kohortlar tek kaynak sayılır, `anchors.csv` | makaleler |

Ortak birim, kaydedilmiş setin e1RM'idir. Her uygulamanın formülü 8 tekrarda bizim eğrimize çevrilir; laboratuvar 1RM'i, setlerin ortalama 1.89 tekrar yedekle bitirildiği varsayılarak aynı birime indirilir.

Aynı kaldırışa her kaynağın verdiği yüzdelik (30 yaş):

| Kişi ve e1RM | GymStreak | SmartWorkout | Gravitus | Arvo | Lift5x5 | Strength Level | Laboratuvar kohortları | Ortalama | Skor |
|---|---|---|---|---|---|---|---|---|---|
| Erkek 85 kg, bench 90 kg | 79 | 49 | 34 | 85 | — | 33 | 47 | 54 | 56 |
| Erkek 85 kg, squat 110 kg | 82 | 75 | 41 | 81 | 87 | 23 | 39 | 61 | 59 |
| Erkek 85 kg, deadlift 130 kg | 88 | 63 | 41 | — | — | 23 | — | 54 | 53 |
| Kadın 62 kg, bench 37 kg | 58 | 71 | 37 | — | — | 32 | 43 | 48 | 45 |
| Kadın 62 kg, squat 60 kg | 74 | 77 | 45 | — | — | 34 | 19 | 50 | 51 |
| Kadın 62 kg, deadlift 70 kg | 79 | 77 | 43 | — | — | 31 | — | 58 | 55 |

### Uyum: skor − havuz (yüzdelik puan)

| Cinsiyet | Kaldırış | Ort. mutlak | En kötü | En hafif kilo | En ağır kilo |
|---|---|---|---|---|---|
| M | squat | 3.8 | 11.1 | -3.0 | +4.9 |
| M | bench | 2.3 | 4.3 | -2.5 | +0.2 |
| M | deadlift | 3.3 | 8.6 | -5.0 | +5.0 |
| F | squat | 1.3 | 4.9 | +2.4 | +0.1 |
| F | bench | 1.7 | 4.0 | -0.4 | +1.9 |
| F | deadlift | 2.0 | 4.9 | +1.8 | +1.0 |

### Birini dışarıda bırak: salon kaynakları

Kaynak havuzdan çıkarılır, model yeniden kestirilir ve kaynağın kendi yayımladığı yüzdelikler tahmin edilir. İşaretli hata pozitifse model o kaynağın üyelerine daha yüksek skor veriyor, yani o kaynağın üyeleri ötekilerden güçlüdür.

| Çıkarılan kaynak | Satır | Ort. mutlak hata | Ort. hata |
|---|---|---|---|
| GymStreak | 139 | 26.7 | -26.7 |
| SmartWorkout | 24 | 14.3 | -9.7 |
| Gravitus | 105 | 9.2 | +8.8 |
| Arvo | 6 | 31.1 | -31.1 |
| Lift5x5 | 2 | 27.1 | -27.1 |
| Strength Level | 36 | 24.6 | +24.5 |
| Laboratuvar kohortları | 28 | 16.0 | +12.8 |

## Çapa dosyası (genel nüfus, Strength Level, laboratuvar)

`ml/data/anchors.csv`: 124 satır, 28 kaynak. Her satırda URL ve erişim tarihi var; tüm kaynaklar açılıp okundu.

| Kaynak | Nüfus | Satır | Güven | Ne alındı |
|---|---|---|---|---|
| [StrengthLevel-bench](https://strengthlevel.com/strength-standards/bench-press/kg) | gym | 22 | 2 | VA tablosu (80 kg erkek 5 seviye; 60/100/120 kg medyan; kadın 60 kg 5/50/95, 80 kg medyan) + yaş tablosu medyanları |
| [StrengthLevel-squat](https://strengthlevel.com/strength-standards/squat/kg) | gym | 22 | 2 | aynı desen |
| [StrengthLevel-deadlift](https://strengthlevel.com/strength-standards/deadlift/kg) | gym | 22 | 2 | aynı desen |
| [Cooper(ACE)](https://www.acefitness.org/images/webcontent/assets/certification/ace-answers/forms/pt/38_Bench-Press_Assessment_Protocol.pdf) | general | 12 | 1/2 | 1RM bench / VA oran normları (Cooper Institute, ACE'nin izinli yeniden basımı); VA varsayımı E 85 / K 68 kg |
| [FernandezOrtega2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9180020/) | general | 6 | 1/2 | kuvvet antrenmanı yapmayan aktif öğrenciler, ort ± SS → log-normal |
| [Stratton2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC11679921/) | gym | 2 | 1 | direnç antrenmanlı yetişkinler (n=12+12), ort → medyan |
| [Perna2016-NHANES-grip](https://pmc.ncbi.nlm.nih.gov/articles/PMC7197498/) | general | 12 | 3 | NHANES 2011-12 el kavrama medyanları, yalnızca yaş şekli |
| [Telles 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC9265721/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Martins 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13140689/) | gym | 2 | 3 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Morton 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4967245/) | gym | 1 | 3 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Schoenfeld 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC6974452/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Chycki 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC11242161/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Wilborn 2006](https://pmc.ncbi.nlm.nih.gov/articles/PMC2129166/) | gym | 1 | 3 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Poole 2010](https://pmc.ncbi.nlm.nih.gov/articles/PMC2978122/) | gym | 1 | 3 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Jagim 2012](https://pmc.ncbi.nlm.nih.gov/articles/PMC3479057/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Arazi 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8067909/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Hoffman 2012](https://pmc.ncbi.nlm.nih.gov/articles/PMC3506449/) | gym | 2 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Mangine 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4562558/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Miller 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC6413571/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Escalante 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4891923/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Wood 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4993141/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [caffeinated gum trial 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC11813785/) | gym | 2 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Hackett 2022](https://pmc.ncbi.nlm.nih.gov/articles/PMC8877029/) | gym | 2 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Benavente 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC11271399/) | gym | 1 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Garcia-Aguilar 2024](https://pmc.ncbi.nlm.nih.gov/articles/PMC10974361/) | gym | 2 | 2 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Filip-Stachnik 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7763627/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Filip-Stachnik 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8854307/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |
| [Bartolomei 2021](https://pmc.ncbi.nlm.nih.gov/articles/PMC8124453/) | gym | 1 | 1 | antrenmanlı kohort, laboratuvarda ölçülmüş 1RM, ort ± SS → medyan |

### Bulunan ve bulunamayan çapa türleri (§5.2)

- **Yayımlanmış salon standartları — bulundu:** Strength Level (seviye = 5/20/50/80/95. yüzdelik). Kendi kullanıcılarının girdiği kaldırışlardan türetilmiş; kullanıcı kitlesi salon nüfusundan güçlü tarafa yanlı olabilir (gönüllü kayıt), bu yüzden havuzda tek oydur. Yaş tabloları VA'dan bağımsız tek tablo — yaş eğrisi büyük olasılıkla modelden türetilmiş, ham veri değil.
- **Akademik salon kohortları — kısmen:** yalnızca küçük, giriş eşiğiyle kesilmiş örneklemler bulundu. Stratton 2024 (n=24, bench ≥ 0.85/0.4 × VA) güven 1 ile alındı. Macarilla 2022 (n=17, bench ≥ 1.25 × VA ve squat ≥ 1.5 × VA) salon medyanına yakın bir eşikle kesildiği için **alınmadı**.
- **Ölçülmüş antrenmanlı kohortlar (23.12.2026, D35):** açık erişimli laboratuvar çalışmaları. Ölçütler değerlere bakılmadan yazıldı: düzenli direnç antrenmanı yapan, yarışmacı olmayan yetişkinler; serbest ağırlıkla ölçülmüş 1RM; kaldırış alt sınırı yok; cinsiyetler ayrı; vücut ağırlığı bildirilmiş. Smith makinesi, tahmini 1RM, karma cinsiyet ve alt sınırlı çalışmalar elendi. Güven: n < 20 → 1, 20–39 → 2, ≥ 40 → 3. Deadlift için bu ölçütleri karşılayan kohort bulunamadı; kadınlarda yalnızca küçük örneklemler var. Katılımcılar çoğunlukla 20–30 yaşında gönüllülerdir.
- **Nüfus normları — kısmen:** Cooper Institute bench/VA normları (ACE'nin izinli yeniden basımı; asıl monografa erişilemedi). Kadın tablosunun sütunları düzensiz (60+ "Superior" > 50-59) → güven 1. Leg press normları alınmadı (çapa hareketi değil). Squat/deadlift için nüfus normu bulunamadı. Genç, antrenmansız aktif yetişkin kohortu (Fernandez Ortega 2022, n=355) genel nüfus çapası olarak alındı; tam (derin) squat güç kaldırma derinliği değildir → squat satırları güven 1.
- **Yaş eğrisi — bulundu:** NHANES 2011-12 el kavrama (Perna 2016). Ham değerler lb, kg'ye çevrildi.
- **Bulunamayan / kullanılmayan:** ikincil derleme siteleri (fitnessnorms vb.) birincil kaynak olmadığı için alınmadı; CDC vücut ölçüleri sayfası erişimi reddetti (Cooper VA varsayımı bu yüzden kaynaksız bir varsayım olarak duyarlılıkta ±10 kg oynatıldı); van den Hoek 2024 yarışmacı nüfusudur — P053 akıl sağlığı testinde kullanılır, kalibrasyon çapası değildir.

## Kestirim sonucu

Ağırlıklı ortalama kare artık: 0.0023 (log², σ₀ birimsiz). Bootstrap: kaynak içinde tabakalı satır yeniden örneklemesi, B = 500.

| Nüfus | Cinsiyet | κ (5–95%) | δ bench 20-39 (5–95%) | δ squat 20-39 | δ deadlift 20-39 |
|---|---|---|---|---|---|
| gym | M | 1.10 (0.92–1.23) | 0.346 (0.284–0.423) | 0.440 | 0.375 |
| gym | F | 1.32 (1.13–1.51) | 0.399 (0.313–0.494) | 0.459 | 0.498 |
| general | M | 0.87 (0.45–1.29) | 0.399 (0.335–0.457) | 0.493 | 0.428 |
| general | F | 0.87 (0.45–1.29) | 0.482 (0.397–0.547) | 0.542 | 0.581 |

δ = 0.25 → salon medyanı yarışmacı medyanının e^−0.25 ≈ %78'i. κ > 1 → salon nüfusu yarışmacılardan daha geniş yayılır (beklenen: yarışmacılar seçilmiş, homojen bir uçtur).

Yaş ofsetleri A (δ'ya eklenir; pozitif = o yaşta yarışmacılara göre daha fazla düşüş):

| Nüfus | Cinsiyet | 40-49 | 50-59 | 60-69 | 70+ |
|---|---|---|---|---|---|
| gym | M | -0.036 | -0.030 | +0.025 | -0.000 |
| gym | F | -0.024 | +0.027 | +0.072 | +0.051 |
| general | M | -0.028 | -0.023 | -0.080 | -0.226 |
| general | F | -0.076 | -0.097 | -0.189 | -0.201 |

Not: GymStreak'te medyan 18–54 yaş arasında neredeyse düzdür, Strength Level'ın yaş çarpanları ise 40'tan sonra düşer; salon ofseti ikisinin ortasıdır.

## Birini dışarıda bırak: genel nüfus kaynakları

Her kaynak çıkarılır, kalanlarla kestirilir, çıkarılan kaynağın mutlak çapalarının yüzdeliği tahmin edilir (hata = tahmin − yayımlanan yüzdelik). Yaşa göreli çapalar için log hatası.

| Çıkarılan kaynak | Satır | Ort. mutlak yüzdelik hatası | log RMSE |
|---|---|---|---|
| Perna2016-NHANES-grip | 8 | — (göreli) | 0.158 |
| FernandezOrtega2022 | 6 | 23.1 | 0.159 |
| Cooper(ACE) | 12 | 22.1 | 0.182 |

Tüm kaynaklar üzerinden ortalama mutlak yüzdelik hatası: **22.4** puan. Büyük hatalar genel nüfus kaynaklarının azlığını gösterir (bench seviyesi Cooper ile Fernandez Ortega arasındadır), bir kaynağın "yanlış" olduğunu değil. Bant bu kestirimleri de kapsar.

## Duyarlılık: tipik kullanıcılar

Senaryolar: temel; her kaynağın çıkarılması; satırlara eşit ağırlık; yarışmacı referansı olarak tüm OPL (tested + untested); Cooper VA varsayımı ±10 kg; bootstrap 5–95% (salonda kaynak oyları Dirichlet ile yeniden çekilir). Bant = bu zarfın yarı genişliği.

| Kullanıcı | Nüfus | Temel skor | Bootstrap 5–95 | En düşük (senaryo) | En yüksek (senaryo) | ± |
|---|---|---|---|---|---|---|
| Erkek 30 y, 80 kg, bench 80 | gym | 45.9 | 33.0–62.4 | 38.9 (−Arvo) | 51.2 (−Strength Level) | 14.7 |
| Erkek 30 y, 80 kg, bench 80 | general | 58.8 | 43.1–84.5 | 46.8 (−FernandezOrtega2022) | 84.4 (−Cooper(ACE)) | 20.7 |
| Erkek 30 y, 80 kg, squat 100 | gym | 53.2 | 39.6–65.8 | 49.6 (−GymStreak) | 59.4 (−Strength Level) | 13.1 |
| Erkek 30 y, 80 kg, squat 100 | general | 67.5 | 47.9–91.6 | 53.3 (−FernandezOrtega2022) | 91.1 (−Cooper(ACE)) | 21.8 |
| Erkek 30 y, 80 kg, deadlift 140 | gym | 63.4 | 43.9–80.9 | 52.9 (−GymStreak) | 74.1 (−Strength Level) | 18.5 |
| Erkek 30 y, 80 kg, deadlift 140 | general | 80.0 | 52.6–98.5 | 64.5 (−FernandezOrtega2022) | 98.3 (−Cooper(ACE)) | 22.9 |
| Erkek 50 y, 90 kg, bench 90 | gym | 58.6 | 47.0–71.2 | 50.5 (−Strength Level) | 66.5 (−GymStreak) | 12.1 |
| Erkek 50 y, 90 kg, bench 90 | general | 73.3 | 53.9–96.2 | 63.9 (−FernandezOrtega2022) | 86.9 (−Perna2016-NHANES-grip) | 21.1 |
| Kadın 30 y, 65 kg, bench 40 | gym | 50.7 | 39.7–63.7 | 44.7 (−SmartWorkout) | 56.9 (−Strength Level) | 12.0 |
| Kadın 30 y, 65 kg, bench 40 | general | 67.4 | 50.6–88.8 | 48.7 (−FernandezOrtega2022) | 93.6 (−Cooper(ACE)) | 22.5 |
| Kadın 30 y, 65 kg, squat 70 | gym | 61.5 | 47.0–76.1 | 55.5 (−SmartWorkout) | 67.9 (−Strength Level) | 14.6 |
| Kadın 30 y, 65 kg, squat 70 | general | 81.7 | 65.1–98.5 | 59.7 (−FernandezOrtega2022) | 98.9 (−Cooper(ACE)) | 19.6 |

Karşılaştırma: aynı kullanıcı (Erkek 30 y, 80 kg, bench 80) yarışmacı referansında 1.8. yüzdelikte.

## Boy / BMI düzeltmesi deneyi (§7)

`bw_eff = 25·h² + β·(bw − 25·h²)` (BMI > 25 ise). Çapaların hiçbirinde bireysel boy yok; deney varsayılan boylarla yapıldı. Ölçütler: ağırlıklı RSS ve LOSO ortalama mutlak yüzdelik hatası.

| Varyant | Ağırlıklı RSS | LOSO MAE (puan) |
|---|---|---|
| düzeltme yok | 0.0023 | 22.4 |
| varsayılan boy 177/164, β=0.5 | 0.0026 | 22.8 |
| varsayılan boy 177/164, β=0.25 | 0.0029 | 23.0 |
| FO boyu 170.5/158.2, β=0.5 | 0.0028 | 23.9 |
| FO boyu 170.5/158.2, β=0.25 | 0.0033 | 24.5 |

**Sonuç: kapalı.** Hiçbir kaynak bireysel boy vermiyor; varsayılan boyla yapılan düzeltme iki ölçütü birden iyileştirmiyor. Boy toplanmaya devam eder; uygulama verisiyle yeniden denenir (`bmi_correction.enabled = false`).

## Sınırlar

- Hiçbir kaynak salona giden herkesin rastgele örneklemi değildir. Uygulama kullanıcısı antrenmanını kaydeden, laboratuvar gönüllüsü deneye katılan kişidir. Eşit oy bir ölçüm değil, bu belirsizlikte verilmiş bir karardır (D71).
- Kaynaklar birbirinden çok ayrılıyor (yukarıdaki oy tablosu); bandın asıl nedeni budur.
- Uygulamaların e1RM'i 8 tekrarlık setten geldiği varsayılarak bizim eğrimize çevrilir. Kaynaklar RIR'ı hesaba katmaz; ATROX kayıtlı RIR'ı tekrara ekler, bu yüzden RIR yazan kullanıcı aynı setle biraz daha yüksek skor alır.
- Lift5x5 en iyi seti değil 5 tekrarlık çalışma ağırlığını, Arvo yalnızca 89 ve 53 erkeği anlatır; ikisi de tek oydur.
- δ kiloya bağlı değildir: en hafif erkeklerde skor havuzdan birkaç puan düşük, en ağırlarda birkaç puan yüksektir (uyum tablosu).
- Genel nüfusun çapası az ve dağınıktır; bench dışında ölçülmüş nüfus normu yoktur.
- `OPL tümü` senaryosu ampirik hücre çeyreklerini kullanır; orada z log-normal varsayımla yaklaşıklanır.
- Faz 10'da uygulama verisi bu δ/κ'yı önsel olarak kullanıp Bayesçi günceller (§12).

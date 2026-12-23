# P055 — Nüfus kalibrasyonu raporu

> Otomatik üretildi: `make calibrate` (`gymml.calibration.run`). Elle düzenlemeyin; metin değişiklikleri `run.py` içindeki şablona yapılır.

## Özet

- **Salon referansı belirsizlik bandı:** tipik kullanıcılarda medyan **±9.5** yüzdelik puan (en kötü ±12.7).
- **Genel nüfus referansı:** medyan ±21.7, en kötü ±24.2 puan — çapası az ve dağınık; salon referansından belirgin şekilde daha belirsiz.
- Dokümandaki ±8–12 tahmini bu ölçümle değiştirildi (`docs/03-ML-MODEL.md` §5.3).
- Yarışmacı referansı: `p053-winner-A` (P057'den itibaren varsayılan P053 kazananı Spline-LMS; `--reference opl` ampirik OPL referansını kullanır). "OPL tümü" senaryosu ampirik tested+untested referansıyla karşılaştırır.
- BMI düzeltmesi: **kapalı** (aşağıda).

## Model

Yer-ölçek (§5.1): `m_g = m_c − δ_g`, `s_g = κ_g · s_c`, skor `Φ((z_c + δ / s_c) / κ)`. `z_c`, yarışmacı modelinin kendi dağılımındaki z'dir (`Φ⁻¹(F(y))`), uygulamadakiyle aynı. 23.12.2026'ya kadar kestirim `z_c = (ln kg − m_c) / s_c` varsayıyordu; yarışmacı dağılımının alt kuyruğu log-normalden uzun olduğu için uygulamadaki yüzdelikler yayımlananlardan sapıyordu (D35). Parametrizasyon:

```
δ_g(cinsiyet, kaldırış, bant) = D_g(cinsiyet) + L(cinsiyet, kaldırış) + A_g(cinsiyet, bant)
κ_g (nüfus başına tek)
```

- `L` bench için 0 ve iki nüfusta ortak (genel nüfusta deadlift çapası yok; kaldırışlar arası fark salon çapalarından öğrenilir).
- `A` referans bantta (20-39) 0. Yaş ofsetleri yaşa göreli çapalardan (Strength Level yaş tabloları, NHANES el kavrama) ve Cooper yaş bantlarından gelir.
- Tahmin parametrelerde doğrusal → ağırlıklı en küçük kareler; ağırlık = reliability / √(kaynağın satır sayısı); nominal çapa hatası σ₀ = 0.05 log. Zayıf önseller: A ~ N(0, 0.5²), κ ~ N(1, 1²), D, L ~ N(0, 2²) — yalnızca çapası olmayan hücreleri tanımlı tutar.
- Yaşa göreli çapa (VA'sı olmayan satır): aynı kaynak/cinsiyet/kaldırış/yüzdeliğin 20-39 satırına log farkı, yarışmacının aynı farkıyla karşılaştırılır. El kavrama gücü için yarışmacı farkı üç kaldırışın ortalamasıdır (varsayım: genel nüfusta kaldırış gücü yaşla el kavrama gücüyle aynı oranda düşer).
- `S`: kendi kaydeden topluluğun (Strength Level) ölçülmüş kohortlara göre log farkı, kestirim **+0.089** (≈ %9 daha güçlü). Bu kaynak yayılımı, kaldırış ve yaş farklarını taşır; seviyeyi ölçülmüş 1RM'ler belirler. S skora girmez.
- `age_band = all` olan tablolar (Strength Level vücut ağırlığı tabloları) 20-39 kabul edilir.

## Çapa dosyası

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

- **Yayımlanmış salon standartları — bulundu:** Strength Level (seviye = 5/20/50/80/95. yüzdelik). Kendi kullanıcılarının girdiği kaldırışlardan türetilmiş; kullanıcı kitlesi salon nüfusundan güçlü tarafa yanlı olabilir (gönüllü kayıt). Yaş tabloları VA'dan bağımsız tek tablo — yaş eğrisi büyük olasılıkla modelden türetilmiş, ham veri değil.
- **Akademik salon kohortları — kısmen:** yalnızca küçük, giriş eşiğiyle kesilmiş örneklemler bulundu. Stratton 2024 (n=24, bench ≥ 0.85/0.4 × VA) güven 1 ile alındı. Macarilla 2022 (n=17, bench ≥ 1.25 × VA ve squat ≥ 1.5 × VA) salon medyanına yakın bir eşikle kesildiği için **alınmadı**.
- **Ölçülmüş antrenmanlı kohortlar (23.12.2026, D35):** açık erişimli laboratuvar çalışmaları. Ölçütler değerlere bakılmadan yazıldı: düzenli direnç antrenmanı yapan, yarışmacı olmayan yetişkinler; serbest ağırlıkla ölçülmüş 1RM; kaldırış alt sınırı yok; cinsiyetler ayrı; vücut ağırlığı bildirilmiş. Smith makinesi, tahmini 1RM, karma cinsiyet ve alt sınırlı çalışmalar elendi. Güven: n < 20 → 1, 20–39 → 2, ≥ 40 → 3. Deadlift için bu ölçütleri karşılayan kohort bulunamadı; kadınlarda yalnızca küçük örneklemler var. Katılımcılar çoğunlukla 20–30 yaşında gönüllülerdir.
- **Nüfus normları — kısmen:** Cooper Institute bench/VA normları (ACE'nin izinli yeniden basımı; asıl monografa erişilemedi). Kadın tablosunun sütunları düzensiz (60+ "Superior" > 50-59) → güven 1. Leg press normları alınmadı (çapa hareketi değil). Squat/deadlift için nüfus normu bulunamadı. Genç, antrenmansız aktif yetişkin kohortu (Fernandez Ortega 2022, n=355) genel nüfus çapası olarak alındı; tam (derin) squat güç kaldırma derinliği değildir → squat satırları güven 1.
- **Yaş eğrisi — bulundu:** NHANES 2011-12 el kavrama (Perna 2016). Ham değerler lb, kg'ye çevrildi.
- **Bulunamayan / kullanılmayan:** ikincil derleme siteleri (fitnessnorms vb.) birincil kaynak olmadığı için alınmadı; CDC vücut ölçüleri sayfası erişimi reddetti (Cooper VA varsayımı bu yüzden kaynaksız bir varsayım olarak duyarlılıkta ±10 kg oynatıldı); van den Hoek 2024 yarışmacı nüfusudur — P053 akıl sağlığı testinde kullanılır, kalibrasyon çapası değildir.

## Kestirim sonucu

Ağırlıklı ortalama kare artık: 0.0053 (log², σ₀ birimsiz). Bootstrap: kaynak içinde tabakalı satır yeniden örneklemesi, B = 500.

| Nüfus | Cinsiyet | κ (5–95%) | δ bench 20-39 (5–95%) | δ squat 20-39 | δ deadlift 20-39 |
|---|---|---|---|---|---|
| gym | M | 1.40 (1.26–1.54) | 0.271 (0.251–0.288) | 0.347 | 0.314 |
| gym | F | 1.40 (1.26–1.54) | 0.324 (0.247–0.391) | 0.357 | 0.378 |
| general | M | 0.86 (0.45–1.28) | 0.401 (0.342–0.457) | 0.477 | 0.444 |
| general | F | 0.86 (0.45–1.28) | 0.486 (0.380–0.547) | 0.519 | 0.541 |

δ = 0.25 → salon medyanı yarışmacı medyanının e^−0.25 ≈ %78'i. κ > 1 → salon nüfusu yarışmacılardan daha geniş yayılır (beklenen: yarışmacılar seçilmiş, homojen bir uçtur).

Yaş ofsetleri A (δ'ya eklenir; pozitif = o yaşta yarışmacılara göre daha fazla düşüş):

| Nüfus | Cinsiyet | 40-49 | 50-59 | 60-69 | 70+ |
|---|---|---|---|---|---|
| gym | M | -0.029 | +0.041 | +0.096 | +0.071 |
| gym | F | -0.030 | +0.020 | +0.065 | +0.044 |
| general | M | -0.028 | -0.023 | -0.081 | -0.226 |
| general | F | -0.077 | -0.097 | -0.190 | -0.201 |

Not: salon (Strength Level) yaş tabloları yarışmacılardan daha dik, genel nüfus (el kavrama) daha yatık bir düşüş ima ediyor. Yaşlı yarışmacılar seçilmiş güçlü bir gruptur, bu yüzden genel nüfus için bu yön beklenir; salon yönü Strength Level'ın yaş çarpanlarından gelir ve tek kaynaklıdır.

## Birini dışarıda bırak (kaynak bazında)

Her kaynak çıkarılır, kalanlarla kestirilir, çıkarılan kaynağın mutlak çapalarının yüzdeliği tahmin edilir (hata = tahmin − yayımlanan yüzdelik). Yaşa göreli çapalar için log hatası.

| Çıkarılan kaynak | Satır | Ort. mutlak yüzdelik hatası | log RMSE |
|---|---|---|---|
| https://pmc.ncbi.nlm.nih.gov/articles/PMC10974361/ | 2 | 9.5 | 0.078 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC11242161/ | 1 | 0.2 | 0.001 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC11271399/ | 1 | 19.6 | 0.129 |
| Stratton2024 | 2 | 14.2 | 0.116 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC11813785/ | 2 | 17.8 | 0.137 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC13140689/ | 2 | 6.1 | 0.039 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC2129166/ | 1 | 4.5 | 0.028 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC2978122/ | 1 | 5.8 | 0.035 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC3479057/ | 1 | 1.0 | 0.006 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC3506449/ | 2 | 12.9 | 0.093 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC4562558/ | 1 | 4.2 | 0.026 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC4891923/ | 1 | 4.0 | 0.025 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC4967245/ | 1 | 2.2 | 0.014 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC4993141/ | 1 | 8.3 | 0.051 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC6413571/ | 1 | 18.4 | 0.116 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC6974452/ | 1 | 6.8 | 0.042 |
| Perna2016-NHANES-grip | 8 | — (göreli) | 0.157 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC7763627/ | 1 | 11.1 | 0.090 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC8067909/ | 1 | 23.6 | 0.166 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC8124453/ | 1 | 25.2 | 0.218 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC8854307/ | 1 | 7.1 | 0.057 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC8877029/ | 2 | 10.6 | 0.066 |
| FernandezOrtega2022 | 6 | 24.2 | 0.172 |
| https://pmc.ncbi.nlm.nih.gov/articles/PMC9265721/ | 1 | 13.1 | 0.082 |
| StrengthLevel-bench | 20 | 10.5 | 0.092 |
| StrengthLevel-deadlift | 20 | 6.4 | 0.071 |
| StrengthLevel-squat | 20 | 10.0 | 0.099 |
| Cooper(ACE) | 12 | 23.1 | 0.186 |

Tüm kaynaklar üzerinden ortalama mutlak yüzdelik hatası: **12.7** puan. Yorum: tek kaynağın taşıdığı parametreler (ör. deadlift'in kaldırış farkı yalnızca Strength Level-deadlift'ten, genel nüfus bench seviyesi Cooper ile Fernandez Ortega arasında) o kaynak çıkınca önsele düşer — büyük hatalar kaynak sayısının azlığını gösterir, bir kaynağın "yanlış" olduğunu değil. Bu yüzden bant LOSO kestirimlerini de kapsar.

## Duyarlılık: tipik kullanıcılar

Senaryolar: temel; her kaynağın çıkarılması; S farkı yok; ölçülmüş kohortlar yok; eşit ağırlık; yalnız reliability ağırlığı; yarışmacı referansı olarak tüm OPL (tested + untested); Cooper VA varsayımı ±10 kg; bootstrap 5–95%. Bant = bu zarfın yarı genişliği.

| Kullanıcı | Nüfus | Temel skor | Bootstrap 5–95 | En düşük (senaryo) | En yüksek (senaryo) | ± |
|---|---|---|---|---|---|---|
| Erkek 30 y, 80 kg, bench 80 | gym | 34.9 | 31.3–37.6 | 24.3 (ölçülmüş kohortlar yok) | 35.5 (−StrengthLevel-squat) | 6.6 |
| Erkek 30 y, 80 kg, bench 80 | general | 59.1 | 44.2–81.2 | 46.8 (−FernandezOrtega2022) | 85.0 (−Cooper(ACE)) | 20.4 |
| Erkek 30 y, 80 kg, squat 100 | gym | 37.5 | 30.0–42.7 | 24.1 (ölçülmüş kohortlar yok) | 39.4 (−https://pmc.ncbi.nlm.nih.gov/articles/PMC11813785/) | 9.3 |
| Erkek 30 y, 80 kg, squat 100 | general | 63.5 | 45.4–88.5 | 49.7 (−FernandezOrtega2022) | 88.5 (−Cooper(ACE)) | 21.6 |
| Erkek 30 y, 80 kg, deadlift 140 | gym | 49.3 | 39.5–58.5 | 33.1 (ölçülmüş kohortlar yok) | 51.6 (−https://pmc.ncbi.nlm.nih.gov/articles/PMC10974361/) | 12.7 |
| Erkek 30 y, 80 kg, deadlift 140 | general | 83.3 | 61.7–99.3 | 64.4 (seviye farkı S yok) | 99.1 (−Cooper(ACE)) | 18.8 |
| Erkek 50 y, 90 kg, bench 90 | gym | 56.2 | 50.9–60.2 | 45.7 (ölçülmüş kohortlar yok) | 57.6 (−StrengthLevel-squat) | 7.3 |
| Erkek 50 y, 90 kg, bench 90 | general | 73.4 | 53.4–97.1 | 63.9 (−FernandezOrtega2022) | 87.1 (−Cooper(ACE)) | 21.9 |
| Kadın 30 y, 65 kg, bench 40 | gym | 41.3 | 31.5–49.6 | 25.7 (ölçülmüş kohortlar yok) | 43.9 (−Stratton2024) | 12.0 |
| Kadın 30 y, 65 kg, bench 40 | general | 68.2 | 46.9–89.7 | 48.7 (−FernandezOrtega2022) | 94.8 (−Cooper(ACE)) | 24.0 |
| Kadın 30 y, 65 kg, squat 70 | gym | 47.0 | 40.9–58.5 | 39.2 (ölçülmüş kohortlar yok) | 53.8 (−https://pmc.ncbi.nlm.nih.gov/articles/PMC10974361/) | 9.7 |
| Kadın 30 y, 65 kg, squat 70 | general | 78.2 | 49.8–98.1 | 51.4 (−FernandezOrtega2022) | 98.0 (−Cooper(ACE)) | 24.2 |

Karşılaştırma: aynı kullanıcı (Erkek 30 y, 80 kg, bench 80) yarışmacı referansında 1.8. yüzdelikte.

## Boy / BMI düzeltmesi deneyi (§7)

`bw_eff = 25·h² + β·(bw − 25·h²)` (BMI > 25 ise). Çapaların hiçbirinde bireysel boy yok; deney varsayılan boylarla yapıldı. Ölçütler: ağırlıklı RSS ve LOSO ortalama mutlak yüzdelik hatası.

| Varyant | Ağırlıklı RSS | LOSO MAE (puan) |
|---|---|---|
| düzeltme yok | 0.0053 | 12.7 |
| varsayılan boy 177/164, β=0.5 | 0.0060 | 13.5 |
| varsayılan boy 177/164, β=0.25 | 0.0067 | 14.0 |
| FO boyu 170.5/158.2, β=0.5 | 0.0065 | 13.9 |
| FO boyu 170.5/158.2, β=0.25 | 0.0077 | 14.6 |

Vekil kontrol: Strength Level erkek medyan satırlarında yüzdelik hatası VA'ya göre (ağır kullanıcılarda sistematik sapma BMI etkisine işaret ederdi):

| Kaldırış | VA | Hata (puan) |
|---|---|---|
| bench | 60 | -6.4 |
| bench | 80 | +6.4 |
| bench | 100 | +13.4 |
| bench | 120 | +20.6 |
| deadlift | 60 | -2.3 |
| deadlift | 80 | +9.5 |
| deadlift | 100 | +19.5 |
| deadlift | 120 | +29.0 |
| squat | 60 | +1.8 |
| squat | 80 | +11.1 |
| squat | 100 | +18.8 |
| squat | 120 | +24.8 |

**Sonuç: kapalı.** Düzeltme RSS'i ve LOSO hatasını iyileştirmedi, tersine kötüleştirdi. Nedenleri: (1) çapalar bireysel boy taşımıyor (yalnızca varsayılan boy) ve yarışmacı verisinde de boy yok; (2) vekil tablo düzeltmenin varsaydığının tersini gösteriyor — Strength Level'da ağır kullanıcıların medyanı yarışmacı VA eğrisinin öngördüğünden *yüksek* (hata VA ile artıyor); BMI düzeltmesi ağır kullanıcının etkin VA'sını düşürüp bu farkı büyütür. Bu eğim tek kaynaklıdır (Strength Level'ın kendi tablo modeli olabilir). Boy toplanmaya devam eder; v2'de uygulama verisiyle (boy × e1RM) yeniden denenir (`bmi_correction.enabled = false`).

## Sınırlar

- Çapa sayısı az ve kaynaklar heterojen; özellikle genel nüfus ve kadın tarafı zayıf.
- Laboratuvar kohortları da rastgele örneklem değildir: deneye gönüllü olan, çoğu genç sporculardır. Haftada bir uğrayan bir salon üyesi bu gruptan zayıf olabilir.
- κ nüfus başına tek değer (cinsiyet/kaldırış başına değil; ayrı kestirimde genel nüfus kadın κ'sı tanımsız kaldı); yaşa ve VA'ya göre ölçek değişimi yalnızca yarışmacı ölçeğinden gelir.
- δ VA'ya bağlı değil (§5.1). Strength Level satırları yarışmacılardan daha dik bir VA eğimi ima ediyor (BMI bölümündeki vekil tablo): 60 kg'da skor fazla, 120 kg'da az tahmin ediliyor olabilir. δ'ya bir log-VA terimi eklemek model biçimini değiştirir → kullanıcı kararına bırakıldı (ILERLEME Ertelenenler).
- `OPL tümü` senaryosu ampirik hücre çeyreklerini kullanır; orada z log-normal varsayımla yaklaşıklanır.
- Faz 10'da uygulama verisi bu δ/κ'yı önsel olarak kullanıp Bayesçi günceller (§12).

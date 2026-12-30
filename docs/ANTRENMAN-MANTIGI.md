# Antrenman mantığı — aşamalı yüklenme önerisi (P043)

"Bir sonraki antrenmanda ne yapmalıyım?" sorusunun cevabı `StrengthKit/ProgressionEngine` içinde saf bir fonksiyondur
(`ProgressionEngine.suggest`). Aynı girdi her zaman aynı çıktıyı verir; arayüz ve sunucu bu hesabı tekrar yazmaz.
Aktif antrenmandaki set ön doldurması (`WorkoutPrefill`, `WorkoutSession`) bu öneriyi kullanır; kullanıcı her değeri
değiştirebilir.

## Girdi

| Alan | Kaynak |
|---|---|
| `history` | Hareketin son 6 bitmiş oturumu, en yeni önce; yalnızca tamamlanmış **çalışma** setleri (ısınma yok) |
| `repMin`, `repMax` | Programdaki hedef tekrar aralığı; program yoksa varsayılan **8–12** |
| `targetRir` | Programın hedef RIR'i; yoksa varsayılan **2** |
| `loadClass` | Katalogdan: `squat`, `hip_hinge`, `olympic` → alt vücut bileşik; `isolation_*` veya `mechanic = isolation` → izolasyon; gerisi üst vücut bileşik |
| `roundingStepKg` | Kullanıcının birimindeki en küçük plaka adımı (2,5 kg veya 5 lb), kg olarak |

Geçmişi olmayan hareket için öneri **yoktur**; ön doldurma eski davranışla (program hedefleri / boş setler) çalışır.

## Ağırlık adımı

`artış = max(sınıfın istenen adımı → plaka adımına en yakın katı, 1 plaka adımı)`

| Sınıf | İstenen | kg (adım 2,5) | lb (adım 5 lb) |
|---|---|---|---|
| Alt vücut bileşik | 5 kg | 5 kg | 10 lb |
| Üst vücut bileşik | 2,5 kg | 2,5 kg | 5 lb |
| İzolasyon | 1,25 kg | 2,5 kg (en az 1 adım) | 5 lb |

Yeni ağırlık her zaman plaka adımının katıdır.

## Kural tablosu (yukarıdan aşağıya, ilk eşleşen kazanır)

Oturum başarımı = oturumun en iyi e1RM'i (geçici Epley; tamamen vücut ağırlığıysa en iyi tekrar). Önceki oturuma göre
**%1'den fazla artış = ilerleme**, **%1'den fazla düşüş = gerileme**, aradaki = durgun.

| # | Koşul | Öneri | Gerekçe anahtarı |
|---|---|---|---|
| 1 | Geçmiş yok | Öneri yok | — |
| 2 | En ağır set 0 kg (vücut ağırlığı) | aynı, en zayıf set + 1 tekrar | `addRepBodyweight` |
| 3 | Son üç karşılaştırmanın hepsi ilerleme değil (en az 4 oturum) | son en ağır ağırlığın **%90'ı** (plakaya yuvarlı, öncekinden en az 1 adım hafif, en az 1 adım) × `repMax` | `deload` |
| 4 | Son iki karşılaştırma gerileme | aynı ağırlık, en zayıf setin tekrarı (≤ `repMax`) | `recovery` |
| 5 | Ort. RIR ≤ hedef − 1 (hedefe göre zor) | aynı ağırlık, en zayıf setin tekrarı | `holdHard` |
| 6 | Tüm setler en ağır ağırlıkta ve ≥ `repMax` | ağırlık + artış, `repMin`; RIR ≥ hedef + 2 ise artış **2 katı** | `addWeight` / `addWeightFast` |
| 7 | Diğer | aynı ağırlık, en zayıf set + 1 tekrar (RIR ≥ hedef + 2 ise **+2**), `repMax` ile sınırlı; aynı ağırlıkta geçen sefer daha çok yapan set o sayıda kalır (7, 6, 5 → 7, 6, 6) | `addRep` / `addRepsFast` |

Notlar:
- RIR kuralları yalnızca RIR girilmiş setlerin ortalamasına bakar; hiç RIR yoksa "hedefte" sayılır.
- 3. kural 4'ten önce gelir: üç ardışık gerileme de deload'dır, iki gerileme toparlanma notudur.
- Deload sayımı sıfırlar: bir oturumun en ağır seti, öncekinin deload ağırlığına (3. kural) eşit veya altındaysa ilerleme
  o oturumdan yeniden sayılır. Aksi halde hafif oturum "gerileme" sayılır, bir sonraki deload hemen gelir ve ağırlık
  yalnızca düşerdi. Toparlanma sayımı sıfırlamaz; kullanıcı ilerleyince (e1RM > %1) zincir kırılır.

## Ön doldurma

`WorkoutPrefill.sets(target:last:suggestion:)` öneri varsa **her çalışma setine** `ağırlık × tekrar` yazar. Set sayısı
programın `targetSets`'idir; program yoksa geçen seferki çalışma seti sayısı (en az 1). RIR programın hedef RIR'idir.
Program yoksa geçen seferki ısınma setleri aynen korunur. Öneri yoksa eski davranış geçerlidir.

Gerekçe cümlesi hareket kartında (set tablosunun üstünde) gösterilir: "Hedef 62,5 kg × 8. …". Cümle şablonları String
Catalog'da (`progression.*`), Türkçe + İngilizce.

## Bilinen sınırlar

- Öneri bir setin tutabileceğini aşmaz (1000 kg, 100 tekrar; `public.sets` kısıtları). Aşan tek öneri bütün antrenmanın başlamasını engellerdi.
- e1RM geçici Epley'dir (`TODO(P061)`); bu yüzden "ilerleme/gerileme" eşiği kaba.
- Özel hareketler katalog sınıfı taşımadığı için "üst vücut bileşik" sayılır.
- Süperset, düşürme seti ve başarısızlık setleri çalışma seti olarak hesaba girer (ısınma hariç).
- Aralık dışı (ör. 20 tekrar) geçmişte öneri ağırlığı artırıp `repMin`'e döner; programsız hareketlerde varsayılan aralık 8–12'dir.

## Haftalık hacim ve kas katkısı (P066)

Kas haritasının "son 7 gün" modu ve kas detayındaki haftalık sütunlar **çalışma hacmi**ne bakar. Hacim `MuscleVolume`
(DataKit) içinde saf bir fonksiyondur.

| Kural | Değer |
|---|---|
| Sayılan set | Biten antrenmanlardaki **tamamlanmış, ısınma olmayan** setler (düşürme ve başarısızlık dahil) |
| Birincil kas | set başına **1 set** |
| İkincil kas | set başına **0,5 set** |
| Hem birincil hem ikincil listelenen kas | yalnızca birincil sayılır |
| Kas bölgesi (göğüs, sırt, omuz, kol, bacak, karın) | bir set her bölgede **bir kez** sayılır, o bölgedeki en güçlü rolüyle (1 ya da 0,5); kaslar toplanmaz, yoksa 2 set squat bacakta 5 set görünür |
| Pencere | "Son 7 gün" bugün dahil 7 gün; haftalık sütunlar art arda 4 adet 7 günlük pencere (takvim haftası değil) |
| Özel hareketler | Kas bilgisi olmadığı için sayılmaz |

Kas skoruna katkı hacimden ayrıdır: kas skoru modelin ağırlığıyla birincil **1,0**, ikincil **0,4** alır
(`params.aggregate.muscleWeights`). Detay sayfasındaki "pay" bu rol ağırlıklarının toplamdaki oranıdır; güven, bayatlık ve
makine ağırlıkları skorun içinde ayrıca uygulanır ama payda gösterilmez.

## Toparlanma

Her kasın ne kadar daha dinleneceği kayıtlı setlerden hesaplanır (`RecoveryModel`, DataKit). Saklanmaz: geçmiş değişince sonuç
da değişir, her cihaz aynı sonucu bulur. Çalışmalar kişiye özel sayı değil aralık verir; ekranda "tahmin" denir, ağrı ya da
sakatlık hakkında bir şey söylenmez, antrenman hiçbir zaman engellenmez.

| Kural | Değer |
|---|---|
| Yük | Yukarıdaki hacim kuralı: birincil 1, ikincil 0,5 set; ısınma ve kardiyo sayılmaz |
| Zorluk | RPE ≥ 9 (RIR ≤ 1) ×1,25 · RPE ≤ 6 (RIR ≥ 4) ×0,7 · bilinmiyorsa ×1 |
| Dinlenme | `72 sa × (1 − e^(−set / 4))`; ön bacak, arka bacak, kalça, iç bacak ve belde ×1,2 |
| Az yük | 1 ağırlıklı setin altı kası dinlenmeye almaz |
| Yeniden çalışma | Kalan sürenin yarısı eklenir; süre kısalmaz ve en uzun dinlenmeyi aşmaz |
| Durum | Hazır · az kaldı (≤ 12 saat) · dinleniyor |
| Program günü | En az 2 setle birincil çalışan kaslar; yalnızca "dinleniyor" olanlar için uyarılır |

72, 4, 1,2 ve 0,5 bizim seçimimizdir: 3 set ≈ 38 saat, 6 set ≈ 56 saat, 10 set ≈ 66 saat verir ve
[Morán-Navarro 2017](https://pubmed.ncbi.nlm.nih.gov/28965198/) ile [2024 derlemesinin](https://pubmed.ncbi.nlm.nih.gov/38689583/)
24–72 saatlik aralığında kalır.

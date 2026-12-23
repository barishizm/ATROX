# Araştırma: yazı ve metin

24 Aralık 2026. Her satırda kaynağın gerçekten söylediği yazıldı; benim çıkarımım **Çıkarım** diye ayrıldı. Okunamayanlar
sonda.

## 1. Bir bakışta okuma

**Sawyer, Dobres, Chahine, Reimer (2017), "The Cost of Cool", HFES 2017.** [Tam metin](https://flatisbad.com/resources/Sawyer-HFES17.pdf)
okundu; NN/g'nin [Typography for Glanceable Reading](https://www.nngroup.com/articles/glanceable-fonts/) yazısı bunu özetler.
- 31 kişi, 31–72 yaş, 70 cm uzaktan. Tek kelime bir an görünür, "kelime mi, değil mi" sorulur. 3 ve 4 mm harf, normal ve sıkışık
  genişlik, büyük ve küçük harf; tek yazı ailesi (Frutiger).
- Küçük harfli yazı %26, sıkışık yazı %11,2 daha uzun süre istedi. Küçük punto da yavaşlattı.
- Şekil 3'te sıkışık yazının farkı 3 mm'de belirgin, 4 mm küçük harfte neredeyse yok. Yazarlar genişlik × boy etkileşimini
  anlamlı bulmadı; yani bu görüntü ipucudur, kanıt değil.
- Yazarların sınırları: laboratuvar, tek görev. NN/g ekler: cümle değil tek kelime ölçüldü, ilk harfi büyük yazım ve kalınlık
  ölçülmedi, uzun metinde büyük harf önerilmez.

**Çıkarım.** Dayanak ana etkidir: sıkışık yazı ortalamada %11,2 daha uzun süre istedi. Bunun küçük yazıda daha ağır olduğu
kanıtlanmadı. Ölçek için kabaca: 17 pt SF'de büyük harf telefonda 2 mm kadardır; 35 cm'den bakınca deneydeki 4 mm harfin
70 cm'den kapladığı açıyı kaplar. Salonda telefon çoğu zaman bankta durur ve daha uzaktan okunur (`docs/DESIGN.md`), yani harfler
deneydekinden de küçük görünür. Sıkışık genişliğin okumaya bir yararı gösterilmedi; tek kazancı yerdir.

## 2. Boy ve satır aralığı

- **Apple HIG, Typography** ([JSON sürümü](https://developer.apple.com/tutorials/data/design/human-interface-guidelines/typography.json)):
  iOS varsayılan 17 pt, en az 11 pt. İnce kalınlıklardan kaçın; Regular, Medium, Semibold, Bold kullan. Yazı ailesi sayısını az
  tut. Büyük erişilebilirlik boyutunda da en az o kadar yararlı metin görünsün, kesme az olsun, düzen alt alta geçsin. Sıkışık
  genişliğin varlığını söyler, ne zaman kullanılacağını söylemez.
- **Rello, Pielot, Marcos (2016), "Make It Big!", CHI 2016.** [Tam metin](https://pielot.org/pubs/Rello2016-Fontsize.pdf). 104 kişi,
  göz izleme, 17 inç ekranda Vikipedi; 10–26 punto. Okunurluk 18 puntoya kadar arttı, sonra düzleşti; satır aralığının iki ucu
  (0,8 ve 1,8) kötüydü. Web gövde metni için 18 punto öneriyorlar. Telefon değil masaüstü ölçüldü.
- **TypeType, [Best Mobile App Fonts](https://typetype.org/blog/best-mobile-app-fonts/)**: en fazla iki yazı ailesi, küçük ekranda
  okunurluk, dil desteği. Punto, kalınlık veya genişlik için sayı vermez; kendi yazı tiplerini tanıtan bir listedir.

**Çıkarım.** "Yazılar büyük" şikâyetinin çözümü gövdeyi küçültmek değil. Gövde 17 pt kalır; küçülecek olan 34–52 pt'lik başlıklar.

## 3. Metin miktarı

- **Nielsen (2008), [How Little Do Users Read?](https://www.nngroup.com/articles/how-little-do-users-read/)**: 25 kullanıcının 45.237
  sayfa görüntülemesi. Ortalama ziyarette kelimelerin en çok %28'i okunabilir, %20'si daha olası. Web sayfası verisi, 250 kelime/dk
  varsayımıyla.
- **Morkes, Nielsen (1997), [Concise, SCANNABLE, and Objective](https://www.nngroup.com/articles/concise-scannable-and-objective-how-to-write-for-the-web/)**:
  51 kişi, aynı sitenin beş sürümü. Kısa sürüm %58, kısa + taranabilir + nesnel sürüm %124 daha iyi ölçülen
  kullanılabilirlik verdi.
- **Moran (2016), [Reading Content on Mobile Devices](https://www.nngroup.com/articles/mobile-content/)**: 276 kişi. Telefonda anlama
  masaüstünden pratikte farklı değil; zor metinde kelime başına yaklaşık 30 ms yavaşlama. Yazar yine de kısalık önerir.
- **Carroll ve ark. (1987), "The Minimal Manual"**, Human–Computer Interaction 3.
  [Tam metin](https://davis68.github.io/2016-12-12-ttt-uiuc/files/papers/carroll-minimal-manual-1987.pdf). Tekrarları, önizlemeleri ve
  girişi atılmış, dörtte birinden kısa kılavuzla öğrenme %40 daha kısa sürdü; ikinci deneyde kullanıcılar %58 daha fazla alt görev
  bitirdi. Konu 1980'lerin kelime işlemcisi; uygulama metni değil.

**Çıkarım.** Kısalık anlamayı düşürmüyor, işi hızlandırıyor. Silinecek ilk şey tekrar ve giriş cümlesi.

## 4. Mikrokopi

- **Apple HIG, Writing** ([JSON sürümü](https://developer.apple.com/tutorials/data/design/human-interface-guidelines/writing.json)): daha az
  kelimeyle olabiliyorsa öyle yaz. Düğme fiille başlar. "Your" gibi iyelikler çoğu zaman gereksiz. Boş durum bir sonraki adımı ve
  mümkünse düğmesini verir; kritik bilgi orada durmaz. Hata suçlamaz, ne yapılacağını söyler.
- **NN/g, [UI Copy](https://www.nngroup.com/articles/ui-copy/)**: komut 2–4 kelime, artikelsiz, fiille başlar; onayda "Tamam" yerine
  yapılan iş yazılır. Kılavuz, ölçüm değil.
- **NN/g, [The 3 C's of Informational Microcopy](https://www.nngroup.com/articles/3-cs-microcopy/)**: önce açıklık, sonra kısalık. Üç
  cümleden kısa; birkaç kelime anlamı kolaylaştırıyorsa kalır.
- **NN/g, [Empty States](https://www.nngroup.com/articles/empty-state-interface-design/)**: boş alan durumu söyler, ne geleceğini öğretir,
  işe doğrudan yol verir. Ölçüm değil.

## 5. İyi fitness uygulamalarının ekranları

App Store görüntülerine bakıldı (24 Aralık 2026). Tanıtım görselidir, uygulamanın tamamı değil.

| Uygulama | Görülen |
|---|---|
| [Strong 6.6.2](https://apps.apple.com/app/strong/id464254577) | Set ekranında antrenman adı orta boy, yarı kalın, normal genişlik. Set tablosu gövde boyunda; sütun başlıkları tek kelime (Set, Previous, kg, Reps). Dinlenme süresi ekranın tek büyük rakamı, normal genişlik. |
| [Hevy 3.6.2](https://apps.apple.com/us/app/hevy-workout-tracker-gym-log/id1458862350) | Başlık çubukta küçük ve ortada. Bölüm adları gövde boyunda kalın ("Quick Start", "Routines"), altlarında açıklama yok. Düğme iki kelime ("Start Routine", "New Routine"). |
| [Fitbod 8.45.2](https://apps.apple.com/us/app/fitbod-workout-gym-planner/id1041517543) | Koyu, markalı başlık yazısı var ama gövdenin bir boy üstünde. Satır: ad + "4 Sets · 12 Reps · 25Lb". Cümle yok. |

**Çıkarım.** Üçü de normal genişlik kullanıyor ve başlık altına cümle yazmıyor. ATROX'un 34–52 pt sıkışık siyah başlıkları mağaza
görselindeki reklam başlığına benziyor, uygulama ekranına değil: "web sitesi gibi" hissi buradan geliyor.

## 6. Denenecek kurallar

Bunlar kaynaklardan çıkan varsayımlardır. Yazı genişliği ve kalınlığı `secenekler.md`'deki karşılaştırmada karara bağlanır.

1. Tek aile: SF Pro, normal genişlik. Sıkışık genişlik kullanılmaz (paylaşım kartı gibi resim olarak çizilenler ayrı).
2. Kalınlık en çok Bold; Heavy ve Black yok.
3. Gövde 17 pt kalır, hiçbir yazı 11 pt altına inmez. Başlıklar küçülür.
4. Salonda okunan rakam (ağırlık, tekrar, süre) çevresinden büyük ve normal genişlikte kalır.
5. Küçük büyük harfli etiket yok: deney kısa tek kelimede büyük harfi hızlı buldu, ama burada etiket okunacak şey değil, altındaki
   değer okunacak şey. Etiket sakin kalır (footnote, normal yazım); Türkçede İ/I karışıklığı da biter.
6. Başlık açıksa altı boş. Açıklama yalnızca bir kararı değiştiriyorsa kalır. Düğme 1–3 kelime.

## Okunamayanlar

Material Design yazım sayfası (JavaScript), Dobres ve ark. 2016 ile Hou ve ark. 2022 (PMC robot denetimi). Kaynak olarak
kullanılmadı.

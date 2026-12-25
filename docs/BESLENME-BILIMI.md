# Beslenme hesabının dayanağı

Kod: `DataKit/Nutrition/EnergyPlan.swift`, testleri `EnergyPlanTests.swift`. Ekranda her sayının dökümü ("Bu sayı nereden
geliyor") ve kaynak listesi var. Hesap tahmindir, tıbbi tavsiye değildir.

Atıf sayıları OpenAlex, 23 Aralık 2026. "Bizim seçimimiz" yazan satırlar bir çalışmanın bulgusu değil, kaynağın izin verdiği aralıkta
verdiğimiz ürün kararıdır.

## Dayandığımız beş ana kaynak

| # | Kaynak | Atıf | Ne için |
|---|---|---|---|
| 1 | Ainsworth ve ark., *2011 Compendium of Physical Activities*, Med Sci Sports Exerc. [10.1249/MSS.0b013e31821ece12](https://doi.org/10.1249/MSS.0b013e31821ece12) | 7720 | Antrenmanın enerjisi: birkaç hareketli direnç antrenmanı 3,5 MET (kod 02054) |
| 2 | Jensen ve ark., *2013 AHA/ACC/TOS Guideline for the Management of Overweight and Obesity*, Circulation. [10.1161/01.cir.0000437739.71477.ee](https://doi.org/10.1161/01.cir.0000437739.71477.ee) | 3617 | Alt sınır (kadın 1200–1500, erkek 1500–1800 kcal), açığın büyüklüğü (500 veya 750 kcal, ya da %30), ilk hedef %5–10 |
| 3 | Mifflin ve ark. 1990, Am J Clin Nutr. [10.1093/ajcn/51.2.241](https://doi.org/10.1093/ajcn/51.2.241) | 3099 | Dinlenme enerjisi, 19 yaş ve üstü |
| 4 | Morton ve ark. 2018, Br J Sports Med. [10.1136/bjsports-2017-097608](https://doi.org/10.1136/bjsports-2017-097608) | 1587 | Protein: kas kazancı günde yaklaşık 1,6 g/kg'dan sonra artmıyor |
| 5 | Hall ve ark. 2011, Lancet. [10.1016/S0140-6736(11)60812-X](https://doi.org/10.1016/S0140-6736(11)60812-X) | 1403 | Kilo değişimi zamanla yavaşlar; bu yüzden tahmin aralık olarak verilir |

Tamamlayıcılar: Institute of Medicine DRI 2005 ([10.17226/10490](https://doi.org/10.17226/10490), 4628), Jäger ve ark. ISSN protein 2017
([10.1186/s12970-017-0177-8](https://doi.org/10.1186/s12970-017-0177-8), 1475), EFSA su 2010
([10.2903/j.efsa.2010.1459](https://doi.org/10.2903/j.efsa.2010.1459), 990), Frankenfield ve ark. 2005
([10.1016/j.jada.2005.02.005](https://doi.org/10.1016/j.jada.2005.02.005), 959; Mifflin en güvenilir formül), Helms ve ark. 2014 (393), Hall 2008
([10.1038/sj.ijo.0803720](https://doi.org/10.1038/sj.ijo.0803720), 273), Wishnofsky 1958
([10.1093/ajcn/6.5.542](https://doi.org/10.1093/ajcn/6.5.542), 255), Iraki ve ark. 2019 (132), FAO/WHO/UNU *Human energy requirements* 2004.
Harris–Benedict (1918, 2489) bilerek kullanılmadı: dinlenme enerjisini ortalama %5 fazla verdiği için.

## Hesap

1. **Dinlenme.** 19+: erkek `10·kg + 6,25·cm − 5·yaş + 5`, kadın `… − 161` (Mifflin). 16–18: erkek `17,686·kg + 658,2`, kadın
   `13,384·kg + 692,6` (Schofield, FAO 2004). Cinsiyet belirtilmemişse ikisinin ortası (bizim seçimimiz).
2. **Gündelik hareket, antrenman hariç.** Dinlenmenin katı: oturarak 1,40 · kısmen ayakta 1,55 · çoğunlukla ayakta 1,70 · bedensel iş 1,85.
   FAO/WHO/UNU aralıklarının içinde (1,40–1,69 hareketsiz/hafif, 1,70–1,99 aktif); aralık içindeki nokta bizim seçimimiz.
3. **Antrenman.** `(3,5 − 1) MET × kg × saat`, haftaya bölünür. 1 MET çıkarılır, çünkü dinlenme zaten sayıldı. Süre, son 28 günün gerçek
   antrenmanlarından gelir (biri en çok 150 dakika); kayıt 28 günü doldurana kadar "haftada gün × 60 dakika" (bizim seçimimiz).
4. **Amaç.** Vermek −%10 / −%20 / −%25; almak +%5 / +%10 / +%15; korumak 0. Kılavuzun %30'una ve Iraki'nin %10–20'sine göre temkinli
   (bizim seçimimiz). Kuvvet ve sağlık amacı "koru" ile başlar.
5. **Makrolar.** Protein 1,6 g/kg, açıkta 2,0 g/kg (Morton; ISSN açıkta daha yükseğini destekliyor), enerjinin en çok %35'i; BMI 30'un üstünde
   BMI 30'daki kilo sayılır (bizim seçimimiz). Yağ enerjinin %25'i (DRI aralığı %20–35). Kalan karbonhidrat.
6. **Su** (2026-12-26, `WaterPlan.swift`). Üç parça toplanır, her biri 50 ml'ye yuvarlanır:
   - **Beden ve gün.** Yamada ve ark. 2022, Science ([10.1126/science.abm8668](https://doi.org/10.1126/science.abm8668)), 5.604 kişi, denklem 1,
     R² = 0,47: `1076·PAL + 14,34·kg + 374,9·erkek + 5,823·nem − 0,3529·yaş² + 24,78·yaş + 1,865·°C² − 19,66·°C − 713,1`. PAL olarak
     antrenman hariç gündelik hareket girer. Sonuç bedenin günlük su döngüsüdür, içilecek su değildir: %85'i yenip içilir (Yamada), bunun
     beşte biri yiyecekten sayılır (EFSA varsayımı; Yamada bu payın iyi ölçülmediğini, %20–50 bildirildiğini yazıyor). Yani × 0,68. Taban: kadın
     1,6 L, erkek 2,0 L (EFSA 2,0 / 2,5 L'nin %80'i). Yaş 18–65 aralığında tutulur; EFSA yaşlıya daha az su önermez (bizim seçimimiz).
   - **Bugünkü antrenman.** 7 ml/kg/saat; 6 MET ve üstü kardiyoda 12 ml/kg/saat. 70 kg'da 0,5 ve 0,84 L/saat. NATA 2017
     ([10.4085/1062-6050-52.9.02](https://doi.org/10.4085/1062-6050-52.9.02)) yetişkinde 0,5–4,0 L/saat veriyor; ikinci sayı Barnes ve ark. 2019'daki
     takım sporlarının (yaklaşık 0,83–0,95 L/saat) yanında. Ağırlık antrenmanında ölçülmüş bir ter hızı bulunamadı; alt uç bizim seçimimiz.
     Eskiden sabit ek yoktu, çünkü terleme kişiden kişiye çok değişir; ekran bunun tahmin olduğunu söyler.
   - **Hava.** Aynı denklemde günün ortalama sıcaklığı ile ılıman gün (15 °C, %50 nem, bizim seçimimiz) arasındaki fark, × 0,68. Soğuk eksiltmez,
     nem sıcaklıkla birlikte sayılır, en çok 1 L. Klimalı ortamda yaşayanda etki daha küçüktür (Yamada).
   - **Üst sınır** 4 L (elle en çok 5 L): fazla su da tehlikelidir (hiponatremi, NATA). Eski günler 1,75 / 2,0 L hedefini korur, XP değişmesin diye.
   - Ekleme boyutları: 200 ml su bardağı, 330 ve 500 ml pet şişe, 750 ml spor kapaklı şişe (Türkiye'de satılan ambalajlar); fl oz: 8, 12, 16,9, 24.

## Güvenlik sınırları

| Sınır | Kaynak |
|---|---|
| Hedef hiçbir zaman kadında 1200, erkekte ve belirtilmemişte 1500 kcal'in altına inmez; elle yazılsa da | AHA/ACC/TOS 2013 |
| Hedef dinlenme enerjisinin de altına inmez | Bizim temkinli seçimimiz |
| Açık günde en çok 750 kcal | AHA/ACC/TOS 2013 |
| Kayıp haftada vücut ağırlığının en çok %1'i | Helms 2014 (%0,5–1); CDC ve NHS haftada 0,5–1 kg diyor |
| 18 yaş altında açık yok, hedef kilo yok; elle yazılan hedef korumanın altına inemez | AAP 2016 ergenlerde diyeti önermiyor |
| BMI 18,5 altında açık yok, elle yazılan hedef korumanın altına inemez; hedef kilo BMI 18,5'in altına konamaz | NHLBI/WHO sağlıklı aralık 18,5–24,9 |
| Hedef kiloya varınca açık kendiliğinden biter; kilo hedeften 2 kg'dan fazla uzaklaşmadan yeniden başlamaz | Bizim seçimimiz: günlük tartı oynaması hedefi oynatmasın |
| "Eskisine dön", eski sayı güvenli tabanın altındaysa sunulmaz (ör. doğum tarihi 18 yaş altına düzeltilince) | Yukarıdaki sınırların aynısı |
| Oruç sayacı 18 yaş altında yok | Aynı gerekçe |

## Güncel kalması

Kilo, boy, yaş, cinsiyet veya antrenman değişince yeniden hesaplanır. Fark 50 kcal'den küçükse hedef oynamaz (bir günde 1 kg oynayan
tartı yaklaşık 15 kcal eder). Değişince eski ve yeni sayı, nedeni ve "Eskisine dön" ekranda durur. Elle yazılan hedefe dokunulmaz.

## Haftalık değerlendirme

Formül ortalama bir insanı bilir. Dört haftalık kayıt kişinin kendisini gösterir:

`harcanan = yenenlerin günlük ortalaması − tartı eğilimi (kg/gün) × 7700`

Tartı eğilimi bütün tartılardan geçen en küçük kareler doğrusudur; tek bir günün suyu sonucu oynatmaz. Hesap `EnergyCheckIn.swift`'te,
elle hesaplanmış örnekleri `EnergyCheckInTests.swift`'te.

| Kural | Değer | Dayanak |
|---|---|---|
| Bakılan süre | Bugün hariç son 28 gün, 4 tam hafta | Hall ve Chow 2011 ([10.3945/ajcn.111.014399](https://doi.org/10.3945/ajcn.111.014399)): %95 aralığın 300 kcal'in altına inmesi için 28 günden uzun, günlük tartı gerekti. Tam hafta: hafta sonu tartısı normal olarak yüksektir (Orsama 2014, [10.1159/000356147](https://doi.org/10.1159/000356147)) |
| Yanılma payı | 1,96 × (tartı ve kayıt belirsizliği); 300 kcal'i aşarsa sonuç gösterilmez | Aynı 300 kcal sınırı |
| Günden güne yeme farkı | %23 | Black 2000 ([10.1038/sj.ijo.0801376](https://doi.org/10.1038/sj.ijo.0801376)) |
| Eksik kaydedilmiş gün | Hedefin %54'ünün altı (iki olağan sapma) baştan sayılmaz; kişi dokunup değiştirir | %23 Black'ten, iki sapma bizim seçimimiz |
| En az kayıt | 14 gün, 21 güne yayılmış 8 tartı | Bizim seçimimiz; pay hesabı asıl denetimdir |
| Tartı gürültüsü | En az 0,4 kg sayılır | Bizim seçimimiz |
| Formül ile kaydın ağırlığı | Belirsizliği az olan daha çok sayılır; formülün sapması %10 | %10, Mifflin'in tek kişideki yanılması; birleştirme biçimi bizim seçimimiz |
| Bir seferde değişim | En çok 150 kcal aşağı, 250 kcal yukarı; haftada bir | Bizim seçimimiz. İnsanlar yediğini eksik yazar (Lichtman 1992, [10.1056/nejm199212313272701](https://doi.org/10.1056/nejm199212313272701): diyete dirençli bir grupta %47); eksik kayıt hedefi aşağı çektiği için iniş yavaş |
| Toplam düzeltme | Formülün en çok %20'si | Bizim seçimimiz |
| Yeni bir hedefin veya varılan hedef kilonun ilk haftası | Sayılmaz | O günlerde değişen çoğunlukla sudur; süre bizim seçimimiz |
| Aynı gün birkaç tartı | Ortalaması tek tartı sayılır | Aynı sabahın tartıları ayrı bilgi değildir |
| Haftada %1'den hızlı kayıp | Hedef aşağı inemez, yalnızca çıkabilir | Yukarıdaki hız sınırı (Helms 2014) |

Yukarıdaki güvenlik sınırlarının hepsi sonuca da uygulanır. 18 yaş altında ve BMI 18,5 altında bir adım hedefi yalnızca yükseltebilir.
Hesap, kayıttaki eski kişiyi değil bugünkü yaş ve kiloyu kullanır. "150 kcal" hesaplanan harcamanın adımıdır; kilo alma planında hedef bunun
%15 fazlası kadar inebilir. Hiç yemek yenmeyen bir gün ile hiçbir şey yazılmayan gün ayırt edilemez; ikisi de sayılmaz, bu yüzden tam gün
oruç tutan birinde sonuç yüksek çıkar. Kişi onaylamadan hiçbir şey değişmez.

Yöntem bu biçimiyle bir çalışmada sınanmadı. En yakın doğrulama Sanghvi ve Hall 2015
([10.3945/ajcn.115.111070](https://doi.org/10.3945/ajcn.115.111070), 140 kişi, 2 yıl): tartıdan hesaplanan yeme değişimi tek kişide kare
ortalama 215 kcal/gün sapıyordu; onlar 7700 yerine dinamik bir model kullandı. Hall ve Chow, Sanghvi ve Black'in tam metni açılamadı; yukarıdaki
sayılar özetlerinden okundu.

## Bilinen eksikler

- Tek kişide formül %10 ve daha fazla yanılabilir; haftalık değerlendirme bunun yalnızca bir kısmını düzeltir ve kayıt eksikse yanlış yöne çekebilir.
- 7700 kcal/kg yalnızca haftalık hız ve tahmin için kullanılır. Hall 2008: zayıf kişilerde gerekenden yüksek, yani onlar biraz daha hızlı
  verebilir; %1 sınırı ve taban bu yüzden açığın üstünde ayrıca durur.
- DRI yağ aralığının ve WHO BMI sınıflamasının özgün sayfaları bu çalışmada açılamadı; BMI aralığı NHLBI sayfasından okundu.
- Gebelik, emzirme, yeme bozukluğu ve hastalıklar hesaba katılmaz; ekranda bu durumda uzmana danışılması yazar.

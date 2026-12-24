# Yazı ve metin çalışması: sonuç

Yazılar küçüldü, sakinleşti ve metinler kısaldı. 139 ekranın hepsi Türkçe ve İngilizce olarak yeniden çekildi.

## Sayılar

| | Önce | Sonra |
|---|---|---|
| Ekranda görünen kelime, 139 ekran (TR) | 5481 | 5048 |
| Ekranda görünen kelime, 139 ekran (EN) | 6140 | 5548 |
| Ekranda görünen uzun metin (TR / EN) | 98 / 96 | 63 / 58 |
| Katalogda 60 karakterden uzun metin (TR / EN) | 286 / 285 | 141 / 137 |
| Katalogda 100 karakterden uzun metin (TR / EN) | 114 / 114 | 58 / 55 |
| Katalogdaki toplam karakter (TR) | 76.189 | 56.624 |
| Katalogdaki toplam karakter (EN) | 75.282 | 55.750 |
| Metin anahtarı | 2573 | 2537 |
| `.system(size:` geçen satır | 76 | 3 (hepsi `DSFont.swift` içinde) |
| Büyük rakam boyu | 15 ayrı değer | 4 (28, 40, 56, 88) |

Ekrandaki kelime sayısı katalog kadar düşmedi: yazılar küçülünce aynı ekrana sayfanın daha fazlası sığıyor. Kalan 60+ karakterlik
metinlerin 25'i koçun hazır soruları. Diğerlerinin çoğu rıza, abonelik, sağlık uyarısı ve hesaplama açıklaması.
Ekran ekran karşılaştırma: `tablo.md`.

## Ne değişti

- **Yazı:** SF Pro'da kaldık. Sıkışık genişlik ve en ağır kalınlıklar gitti, metin boyları 20/17/15/13/11'e indi. Serbest punto yazan kod artık
  lint'ten geçmiyor. Karar `docs/DESIGN.md`, `00-KARARLAR.md` 16j ve `DECISIONS.md` D44–D46'da; karşılaştırılan seçenekler `secenekler.md`'de.
- **Metin:** Başlığı tekrar eden açıklamalar silindi, kalanlar kısaldı. Rıza sayfalarının gövdesi, sözleşme, deneme/yenileme koşulları ve
  hesap silme metinleri iki dilde de değişmedi, rıza sürümü aynı kaldı. Çevrelerindeki kısa notlar (ör. "Yapay zekâ yanılabilir", kota ve
  satın alma hataları, Pro tablosunun satırları) anlamını koruyarak kısaldı. İki dildeki fark tek tek okundu; anlam yitiren üçü (koç kapalı
  notu, hızlı kilo kaybı uyarısı, Pro tablosunda "sınırsız") geri alındı.
- **Salonda okunan rakamlar:** ağırlık/tekrar 20 pt (aynı) ve tuş takımı 40 pt (aynı), ama artık normal genişlikte. Dinlenme çubuğu 56 pt
  (aynı). Tam ekran dinlenme saati 104 sıkışıktan 88 normale, sıradaki set 46'dan 40'a indi.

## Boyut denetimi

Aşağıdaki her sette bütün ekranlar çekildi ve bakıldı; bulunan kesikler düzeltilip o ekranlar yeniden çekildi. Görüntüler `boyutlar/` altında.
Tıklamayla açılan sayfaların gerçekten açıldığı, kareler birbirleriyle karşılaştırılarak denetlendi.

| Cihaz | Yazı boyutu | Görünüm, dil |
|---|---|---|
| iPhone SE | varsayılan | açık, TR |
| iPhone SE | en büyük erişilebilirlik | koyu, EN; kaydırılmış 63 kare açık, EN |
| iPhone SE | en büyük erişilebilirlik | açık, TR; kaydırılmış kareler de var |
| iPhone Pro Max | varsayılan | koyu, EN |
| iPhone Pro Max | en büyük erişilebilirlik | açık, TR |
| iPhone 14 | varsayılan | koyu, TR ve EN (`sonra/`) |

Her cihaz, boyut, dil ve görünümün bütün birleşimleri çekilmedi; tablo yukarıdaki altı seti gösterir. En büyük boyutta bilerek bırakılanlar:

- Satıra sığmayan çok uzun tek kelimeler bölünür ("Measure-ments", "hesaplanıy-or").
- Yazı alanına girilen uzun e-posta sığmayınca üç noktayla biter.
- Alt çubuk, sayfa başlığı ve tuş takımı gibi sabit yerlerde büyüme sınırlıdır.

## Görüntüsü alınamayanlar

Başkasının profili, yönetici ekranları, widget'lar, Canlı Etkinlik, hedef değişikliği sayfası ve yarım kalan antrenman uyarısı. Metinleri ve
yazı belirteçleri düzeltildi ama ekranda görülerek kontrol edilmedi. Gerekçeler `envanter.md` sonunda.

## Değişen testler

Üçü yeni metne uyarlandı veya genişledi: `LocalizedPluralTests` (yeni çoğul kontrolleri), `WeeklySummaryPresenterTests`, `NutritionUITests`.
`CoachSuggestionTests` hazır soru uzunluğunu artık 150'den fazla yerine 100–400 karakter olarak denetliyor, çünkü sorular kısaldı.

## Bilinen kalanlar

- Açık görünümde, koyu fotoğraflı giriş ve kurulum sayfalarında durum çubuğundaki saat siyah kalıyor. Bu çalışmadan önce de böyleydi.
- `ProgressSeriesTests.twoYearHistoryPreparesQuickly` CI makinesi yavaşken 5 saniyelik sınırı aşabiliyor (üç kez: 5,25, 5,04 ve 6,08 sn). Bu dal o koda
  dokunmuyor; test gevşetilmedi, iş yeniden koşuldu.
- `NutritionUITests.testAFoodEnteredForAnotherDayStaysOnThatDay` bir koşuda, takvime dokunuş işlenmediği için düştü; aynı kodla önceki ve
  sonraki koşularda geçti.

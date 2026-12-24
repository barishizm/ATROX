# Yazı ve metin çalışması: sonuç

Yazılar küçüldü, sakinleşti ve metinler kısaldı. 139 ekranın hepsi Türkçe ve İngilizce olarak yeniden çekildi.

## Sayılar

| | Önce | Sonra |
|---|---|---|
| Ekranda görünen kelime, 139 ekran (TR) | 5481 | 5042 |
| Ekranda görünen kelime, 139 ekran (EN) | 6140 | 5542 |
| Ekranda görünen uzun metin (TR / EN) | 98 / 96 | 63 / 58 |
| Katalogda 60 karakterden uzun metin (TR / EN) | 286 / 285 | 141 / 137 |
| Katalogda 100 karakterden uzun metin (TR / EN) | 114 / 114 | 58 / 55 |
| Katalogdaki toplam karakter (TR) | 76.189 | 56.547 |
| Katalogdaki toplam karakter (EN) | 75.282 | 55.673 |
| Metin anahtarı | 2573 | 2537 |
| `.system(size:` geçen satır | 76 | 3 (hepsi `DSFont.swift` içinde) |
| Büyük rakam boyu | 15 ayrı değer | 4 (28, 40, 56, 88) |

Ekrandaki kelime sayısı katalog kadar düşmedi: yazılar küçülünce aynı ekrana sayfanın daha fazlası sığıyor. Kalan 60+ karakterlik
metinlerin 25'i koçun hazır soruları. Diğerlerinin çoğu rıza, abonelik, sağlık uyarısı ve hesaplama açıklaması.
Ekran ekran karşılaştırma: `tablo.md`.

## Ne değişti

- **Yazı:** SF Pro'da kaldık. Sıkışık genişlik ve en ağır kalınlıklar gitti, metin boyları 20/17/15/13/11'e indi. Serbest punto yazan kod artık
  lint'ten geçmiyor. Karar `docs/DESIGN.md`, `00-KARARLAR.md` 16j ve `DECISIONS.md` D44–D46'da; karşılaştırılan seçenekler `secenekler.md`'de.
- **Metin:** Başlığı tekrar eden açıklamalar silindi, kalanlar kısaldı. Rıza metinlerinin anlamı değişmedi, sürümleri aynı kaldı.
- **Salonda okunan rakamlar:** ağırlık/tekrar 20 pt (aynı) ve tuş takımı 40 pt (aynı), ama artık normal genişlikte. Dinlenme çubuğu 56 pt
  (aynı). Tam ekran dinlenme saati 104 sıkışıktan 88 normale, sıradaki set 46'dan 40'a indi.

## Boyut denetimi

Her cihaz ve yazı boyutunda bütün ekranlar çekildi ve tek tek bakıldı; bulunan kesikler düzeltilip yeniden çekildi. Görüntüler `boyutlar/` altında.

| Cihaz | Yazı boyutu | Görünüm, dil |
|---|---|---|
| iPhone SE | varsayılan | açık, TR |
| iPhone SE | en büyük erişilebilirlik | koyu, EN (63 ekranın devamı açık, EN) |
| iPhone Pro Max | varsayılan | koyu, EN |
| iPhone Pro Max | en büyük erişilebilirlik | açık, TR |
| iPhone 14 | varsayılan | koyu, TR ve EN (`sonra/`) |

Her cihaz, boyut, dil ve görünümün bütün birleşimleri çekilmedi; tablo yukarıdaki beş seti gösterir. En büyük boyutta bilerek bırakılanlar:

- Çok uzun tek kelimeler tireyle bölünür ("Measure-ments").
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
- `ProgressSeriesTests.twoYearHistoryPreparesQuickly` CI makinesi yavaşken 5 saniyelik sınırı aşabiliyor (bir kez 5,25 sn). Bu dal o koda
  dokunmuyor; test gevşetilmedi.

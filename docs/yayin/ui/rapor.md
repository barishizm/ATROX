# UI turu raporu

Başlangıç: `Sat Dec 26 16:52:54 EET 2026`

Bitiş: `Sat Dec 26 19:53:01 EET 2026`

Dal `claude/ui-glass`; yalnızca yerel commit. Push, PR, test ve CI yok.

## Palet: beyaz

Ana eylem koyu temada canlı beyaz, griler renksiz, camın arkasında renk yok.

- **Neden:** Üç aday (nar, çam, patlıcan) aynı üç ekranda karşılaştırıldı: [aday-paletler.jpg](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/ui/aday-paletler.jpg). Çam uygulandı, tur
  sırasında yeşili reddettin ve "direkt beyaz, camın arkasına hiç renk koyma" dedin. Görev dosyasındaki "renkli cam" maddesinin
  yerine bu geçti.
- **Renk yalnızca bilgi taşıyor:** seri ve rekor pirinç, altı skor seviyesi, makrolar, su, uyarı ve hata.
- **Açık temada ana düğme siyah.** Beyaz sayfada beyaz düğme görünmüyor. Fotoğraf üstündeki düğmeler orada da beyaz.
- Metin kontrastı hesapla kontrol edildi: her metin rengi üç zeminde de en az 4,5:1.

## Önce / sonra

![Koyu 1](https://raw.githubusercontent.com/barishizm/ATROX/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/ui/once-sonra-koyu-1.jpg)
![Koyu 2](https://raw.githubusercontent.com/barishizm/ATROX/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/ui/once-sonra-koyu-2.jpg)
![Açık](https://raw.githubusercontent.com/barishizm/ATROX/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/ui/once-sonra-acik.jpg)

Kalori halkası bu görüntülerden sonra, isteğinle, alttan açık bir göstergeye dönüştü (DECISIONS D60).

## Yapılanlar

- **Cam düğmeler:** tek stil ailesi. Ana eylem dolu, diğerleri renksiz cam. Kart, satır ve sayfa zemininde cam yok. Alt menüye ve yan
  menüye dokunulmadı. Yan yana duran cam düğmeler ortak bir grupta çiziliyor (`dsGlassGroup`); filtre ve ilk kurulum seçimleri de
  aynı aileye alındı.
- **Beyaza geçişin bozduğu ve düzeltilenler:** vücut figüründe çalışan kaslar görünmez olmuştu; seçili hafta, seçili günün noktası,
  bulunan barkod, biten tarif adımı ve dinlenmenin son üç saniyesi ayırt edilmiyordu.
- **Açık temada kaybolan saat:** ilk kurulum, giriş, canlı antrenman, kalori hedefi soruları ve pişirme modu.
- **Hiza ve tutarlılık:** üst çubuk düğmeleri ayrı duruyor, alttan açılan sayfaların zemini tek, grafik dolguları hafif, kalori
  sayacının ışığındaki sert çizgi yok, silme satırları kırmızı.
- **Belgeler:** KARARLAR 16k, DESIGN.md, DECISIONS D50–D59, CLAUDE.md'nin arayüz satırı.

## Kontrol edilenler (simülatör, iPhone 14, iOS 27)

- Koyu ve açık tema, "Kontrastı Artır", "Saydamlığı Azalt", cam sürgüsünün iki ucu, büyük yazı (6 ekran), geniş pencere.
- Sürgü, saydamlık ve büyük yazı kontrolleri son düzeltmelerden önce yapıldı; sonra yeniden bakılmadı.
- Set tamamlama animasyonu video kaydında kare kare incelendi; göz kırpma yok. Diğer geçişler kaydedilmedi.
- Simülatör ayarları eski hâline getirildi.

## Testler

Hiçbir test yazılmadı ve koşulmadı.

- **Turdan sonra güncellendi:** `PaletteTests.brandColorsAreExact` artık yeni renkleri sabitliyor.
- **Geçmesi beklenir:** aynı dosyadaki kontrast, katman ve seviye testleri. Kuralları elle hesaplandı, ihlal çıkmadı.
- **Belirsiz:** `AccessibilityAuditUITests` (kontrast ve dokunma alanı), paylaşım kartı ve ödeme sayfasına giden arayüz testleri. Bu
  ekranlarda kontroller değişti; kimlikler duruyor, yalnızca `share-format` artık iki ayrı düğmede (`share-format-story`, `-square`).
- SwiftLint ve gizlilik bildirimi denetimi temiz.
- **Turdan sonra düzeltildi:** `nutrition.sources.water` metnindeki yüzde işareti biçim kodu sanılıyordu.

## Denenmeyen ve açık kalanlar

- iOS 26 simülatöründe ve gerçek cihazda bakılmadı.
- Widget'lardan yalnızca orta boy Güç Skoru görüldü; diğerleri ve kilit ekranı görülmedi. Kamera görüntüsü simülatörde yok.
- Bulunan barkod çerçevesi, dinlenmenin son saniyeleri ve grafikte seçili hafta kodda düzeltildi, ekranda görülmedi.
- Alttan açılan sayfaların zemini en son değişti. Sıralama, set düzenleme ve bildirim izni sayfalarına bu değişiklikten
  sonra bakılmadı. Koçun sohbet listesi ile program önizlemesinin zemini de düzeltildi, ekranda görülmedi (rıza ekranının arkasında).
- Dinlenme sayfası, vücut figüründe ağrı seçimi ve kartlar son derlemede görüldü; önce/sonra görüntüleri ondan biraz önce çekildi.
- `sheet/target-change` demo veriyle boş açılıyor; önceden de öyle miydi, bilinmiyor.
- Maskot mavi kaldı. Değişmesi yeni çizim ister.

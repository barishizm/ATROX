# Akışlar

23 Aralık 2026, `claude/flows-rebuild`. ☐ yapılacak · ◐ sürüyor · ☑ bitti (kod, test, görüntü, bağımsız inceleme, CI). Dokunuş
sayıları önerilen değerler kabul edildiğinde yapılan en az dokunuştur; yazılan harfler sayılmaz.

## Sıralama

Rakiplerden çıkan sonuç: Hevy ve Strong hızlı kayıtta iyi ama ne yapacağını söylemez; Fitbod programı kendisi yazar. MacroFactor
başlangıçta formülle tahmin eder, sonra gerçek kilo ve kayıtla düzeltir, kaçırılan günü cezalandırmaz. Cal AI'da ödeme duvarı
uygulamaya girmeden gelir; bunu yapmıyoruz. ATROX'un farkı üçünün tek yerde birleşmesi: antrenman, skor ve kalori aynı profilden
beslenir. Kaynaklar belgenin sonunda.

Önem sırası: (1) ilk açılıştan ilk skora ve ilk programa, (2) yemek kaydı ve inandırıcı bir hedef, (3) antrenman, (4) geri getiren
akışlar (skor, haftalık değerlendirme, hatırlatma), (5) geri kalanı.

## 1. Kayıt, giriş, ilk kurulum

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar | Durum |
|---|---|---|---|---|---|---|---|
| 1.1 | Karşılama | Açılış → 3 sayfa → hesap ekranı | 3 | Geri kaydırma var | Uygulamayı göstermeden hesap ister; girişe giden yol tanıtımın sonunda | Tek etkileşimli sayfa: "Başla" soruları açar, "Hesabım var" her an görünür. Görseldeki uyku simgesi olmayan bir özelliği gösteriyor, kalkar | ☐ |
| 1.2 | Kurulum soruları | Hesap/misafir → 12 soru → ilk set → sonuç | 20+ | Taslak her adımda saklanır; hatada yeniden dene | Uzun; birim ayrı ekran, amaç çoklu ama tek saklanır, gün sayısı sorulur günler sorulmaz, sonunda program yok | 9 kısa soru, vücut üzerinde seçim, gün seçimi; her seçim ekranda bir şeyi değiştirir | ☐ |
| 1.3 | Ölü soru akışı | `PlanQuizView` | – | – | Hiçbir yerden açılmıyor; odak kas ve sahte "plan hazırlanıyor" beklemesi içinde | Silinir, işe yarayan sorusu 1.2'ye taşınır | ☐ |
| 1.4 | Rızalar | Kurulumun sonu | 3 | Kaydedilemezse hata | Profil daha önce hesaba yazılıyor | Kişisel veri hesaba yazılmadan önce; kutular boş gelir | ☐ |
| 1.5 | İlk Güç Skoru | Cetvelle bir set → sonuç → ödeme duvarı | 3 | "Bilmiyorum" ile geçilir | İyi; geriye dönülemiyor | Geri dönüş eklenir | ☐ |
| 1.6 | İlk program | – | – | – | **Yok.** Yanıtlar verilip boş bir ekrana düşülüyor | Yanıtlardan hazır hafta gösterilir, tek dokunuşla kurulur, atlanabilir | ☐ |
| 1.7 | Hesap açma | Kurulumdan önce zorunlu durak | 1–3 | Hata bandı, ağ yoksa yeniden dene | Değer görülmeden isteniyor; "Hesapsız devam et" iPhone 14'te ekranın altında kalıyor, Apple/Google şifre formundan sonra geliyor | Kurulumdan sonra "Kaydını koru"; geçilebilir, Profil'den her an açılır | ☐ |
| 1.8 | E-posta doğrulama | Kayıt → bekleme → bağlantı | 1 | Yeniden gönder (30 sn) | Posta uygulamasına geçiş yok | Posta uygulaması düğmesi, bağlantıdan dönünce kaldığı yer | ☐ |
| 1.9 | Giriş | "Hesabım var" → Apple/Google/e-posta | 2 | Hata bandı | – | Tek ekran | ☐ |
| 1.10 | Şifre sıfırlama | Giriş → e-posta → bağlantı → yeni şifre | 3 | Yeniden gönder | – | Denetlenir | ☐ |
| 1.11 | Misafir → hesap | Profil kartı, koç ve fotoğraf kapıları | 2 | Aktarılamazsa misafir kalır, veri durur | – | 1.7 ile aynı yol; denetlenir | ☐ |
| 1.12 | 16 yaş altı | Doğum tarihi | 1 | Hiçbir şey saklanmaz | – | Kalır | ☐ |

## 2. Kalori ve beslenme

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar | Durum |
|---|---|---|---|---|---|---|---|
| 2.1 | Hedef kurma | "Günlük hedefi belirle" → hedef kilo, tempo, hareket, mutfak, süre, beslenme, plan | 10 | Geri var; kapanınca baştan başlar | Üç soru kaloriyle ilgisiz; gerekçe yok; hız/taban denetimi zayıf | 1–3 soru, canlı sonuç, "bu sayı nereden geliyor" dökümü | ☐ |
| 2.2 | Hedefin güncel kalması | – | – | – | **Yok.** "Otomatik" hedef donuk | Profil, tartı ve antrenmandan yeniden hesaplanır; nedeni ve geri alma ekranda | ☐ |
| 2.3 | Elle hedef | Menü → elle | 5 | – | 800 kcal'e kadar iniyor | Güvenli tabanın altı kaydedilmez, nedeni yazılır | ☐ |
| 2.4 | Arayıp ekleme | Öğün "+" → ara → "+" | 2–3 | Çevrimdışı uyarısı, elle ekle | Yaygın yiyecekte porsiyon değişmiyor; yanlış ekleme geri alınamıyor | Satıra dokununca porsiyon, eklendikten sonra "Geri al" | ☐ |
| 2.5 | Öğünü tekrarla | – | – | – | **Yok.** Her gün aynı kahvaltıyı yiyen tek tek ekliyor | "Dünkü kahvaltı" tek dokunuş | ☐ |
| 2.6 | Hızlı kalori | Diğer → elle ekle → ad, kalori | 5 | – | Yalnızca sayı bilen için uzun | Aramaya "350" yazınca "350 kcal ekle" satırı | ☐ |
| 2.7 | Barkod | Barkod → tara → düzenle → kaydet | 3 | Bulunamazsa elle | – | Denetlenir | ☐ |
| 2.8 | Fotoğraf (Pro) | Kamera → analiz → düzelt → kaydet | 4 | Yeniden dene, rıza | – | Denetlenir | ☐ |
| 2.9 | Ses/metin | Söyle → analiz → kaydet | 4 | aynı | – | Denetlenir | ☐ |
| 2.10 | Düzeltme ve silme | Öğün → kayıt → değiştir/sil | 3 | – | Silinen geri gelmiyor | "Geri al" çubuğu | ☐ |
| 2.11 | Su | Bardak | 1 | Geri al var | – | Kalır | ☐ |
| 2.12 | Oruç | Başlat → plan → bitir | 2 | Erken bitirmede sorar | 18 yaş altına da açık | 18 yaş altında yok | ☐ |
| 2.13 | Tarifler | Tarifler → tarif → pişir → ekle | 3 | Çevrimdışı yerel liste | Mutfak soruları hedefin içinde | Sorular Tarifler'e taşınır | ☐ |
| 2.14 | Antrenman bağı | – | – | – | **Yok.** Antrenman yapılan gün hiçbir şey değişmiyor | Antrenman payı hedefte ayrı görünür; antrenman günü kartta yazar, iki kez sayılmaz | ☐ |
| 2.15 | Haftalık kalori değerlendirmesi | – | – | – | **Yok** | Bkz. 5.1 | ☐ |

## 3. Antrenman

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar | Durum |
|---|---|---|---|---|---|---|---|
| 3.1 | Şablondan program | Antrenman → şablon → günler → oluştur → bitti | 5 | Kaydedilemezse uyarı | Günler ikinci kez soruluyor; gün adı programın adına yazılıyor ("Push · Pzt"), gün değişince yanlış kalıyor | Günler hazır gelir; ad ile gün ayrılır; odak kas eklenir | ☐ |
| 3.2 | Sıfırdan program | Oluştur → günler → adlar → hareketler | 6+ | aynı | aynı | aynı | ☐ |
| 3.3 | Başlatma | Bugün → başlat | 2 | Yarım kalan antrenman sürer | – | Kalır | ☐ |
| 3.4 | Set kaydı | Halka | **1** | Geri al | – | Artmaz (`BACKLOG.md` tablosu) | ☐ |
| 3.5 | Bitirme | Bitir → Bitir | 2 | Açık set, kısa antrenman, boş | – | Kalır | ☐ |
| 3.6 | Özet | Kendiliğinden → bitti | 1 | Kaydedilemezse açık kalır | Sonraki adım yok; yemekle bağı yok | "Sırada" ve günün protein durumu | ☐ |
| 3.7 | Geçmiş ve düzeltme | Saat simgesi → antrenman → düzenle | 3 | Boş durum, hata | – | Denetlenir | ☐ |
| 3.8 | Süreli hareketler | – | – | – | Kaydedilemiyor | `BLOCKED.md` X6 (sunucu sütunu) | ☐ |

## 4. Geri kalan ekranlar

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar ve kanıtı | Durum |
|---|---|---|---|---|---|---|---|
| 4.1 | Güç Skoru | Analiz → skor → hareket | 2 | Skor yoksa maskotlu boş durum | – | Boş durum doğrudan "bu hareketi kaydet"e götürür; UI testi | ☐ |
| 4.2 | Kas ayrıntısı | Analiz → kasa dokun | 2 | Kayıt yoksa sıfırlar | Dört hafta "0" çubuk boş grafik gibi | Veri yoksa grafik yerine ne yapılacağı yazar | ☐ |
| 4.3 | Gelişim ve içgörüler | Analiz → sekme → aralık | 2 | Boş durum | – | Grafik seçimi ve boş durum denetlenir; görüntü | ☐ |
| 4.4 | Ölçüm ekleme | Ölçümler → + → kaydet | 3 | Kaydedilemezse uyarı | Tartı kalori hedefine yansımıyor | 2.2; birim testi | ☐ |
| 4.5 | Koç rızası | Koç → oku → kabul | 2 | Şimdi değil | – | Metin değişmez; reddedince uygulama çalışır, `CoachUITests` | ☐ |
| 4.6 | Koç sohbeti ve öneri | Yaz → gönder → öneriyi uygula | 3 | Kota, ağ, durdurma | Hedef kiloyu ve odak kasları bilmiyor | Sunucu göçü ve bağlam yazılır, `BLOCKED.md` | ☐ |
| 4.7 | Sosyal profil açma | Profil → oluştur → kullanıcı adı | 3 | Ad alınmışsa uyarı | Aynı davet kartı üç ekranda | Kart bir kez; kişi bul ekranı doğrudan oluşturmaya açılır | ☐ |
| 4.8 | Kişi bul, takip, sıralama | Profil → kişi ekle → ara → takip | 4 | Boş kürsü | Profili olmayana neredeyse boş sayfa | 4.7 ile birlikte; `SocialModelTests` | ☐ |
| 4.9 | Şikâyet ve engelleme | Profil sayfası → ⋯ | 3 | Hata uyarısı | – | Korunur; `SocialModelTests` | ☐ |
| 4.10 | Abonelik, geri yükleme | Ayarlar → Abonelik → dene | 3 | Ürün gelmezse yeniden dene | Bir şeyi satın alırken alt çubuk açık kalıyor | Alt çubuk gizlenir; `PaywallTests` | ☐ |
| 4.11 | Profil düzenleme | Profil → Ayarlar → düzenle → kaydet | 4 | Kaydedilemezse uyarı | Odak kas ve antrenman günleri yok | Eklenir; `ProfileUITests` | ☐ |
| 4.12 | Ayarlar | Profil → dişli | 2 | – | Antrenman ayarları telefon değişince kaybolur | `user_settings` satırına bağlanır; birim testi | ☐ |
| 4.13 | Dışa aktarma, içe aktarma | Ayarlar → dosya | 3 | Bozuk dosyada hata | – | `ImportTests`, `ImportModelTests`; görüntü | ☐ |
| 4.14 | Çıkış | Ayarlar → çıkış → onay | 3 | Bekleyen kayıt varsa söyler | – | `AccountModelTests` | ☐ |
| 4.15 | Hesap silme | Ayarlar → sil → uyarı → kelime | 5 | Yeniden dene | – | Korunur; `testDeletingTheAccountNeedsTheWordAndSignsOut` | ☐ |
| 4.16 | Bildirimler | Dinlenme sayacı, haftalık özet | – | İzin yoksa çalışmaya devam eder | Hatırlatma yok; dinlenme bildirimi antrenmanı açmıyor | 5.2; `NotificationRouter` testi | ☐ |
| 4.17 | Widget, kısayol, canlı etkinlik | Ana ekran | 1 | Oturum yoksa boş | – | `WidgetSupportTests`, `LiveActivityTests` | ☐ |

## 5. Eksik akışlar

| # | Akış | Hangi ihtiyacı çözer | Durum |
|---|---|---|---|
| 5.1 | Haftalık kalori değerlendirmesi | Formül kişiye göre yanılır. Kayıtlı yemek ve tartı eğiliminden gerçek tüketim tahmin edilir, hedef küçük adımla düzeltilir; kullanıcı onaylar | ☐ |
| 5.2 | Antrenman günü hatırlatması | Plan var ama kimse hatırlatmıyor. Kapalı gelir, kurulumda ve Ayarlar'da sorulur | ☐ |
| 5.3 | Kilo hedefinin ilerlemesi | Hedef kilo soruluyor, sonra hiç görülmüyor | ☐ |

Eklenmeyecekler: ceza veya seri kaybı bildirimi (utandırır), topluluk akışı (moderasyon yükü), yemek planı/alışveriş listesi (yeni
sunucu ve içerik; tarifler ihtiyacın çoğunu karşılıyor).

## Görüntüler

Önce: `docs/yayin/akislar/once/` (57 ekran, iPhone 14, TR, demo hesabı). İlk çekimde siyah görünen Analiz, kas ve hareket geçmişi
sayfaları ikinci çekimde doldu: uygulama hatası değil, 5 saniyelik bekleme kısa kalmıştı.

## Kaynaklar (rakipler)

[MacroFactor algoritması](https://macrofactor.com/macrofactors-algorithms-and-core-philosophy/) ·
[MacroFactor, eksik kayıt](https://help.macrofactorapp.com/en/articles/29-how-do-macrofactors-coaching-algorithms-deal-with-partially-logged-days) ·
[Fitbod, Hevy, Strong karşılaştırması](https://askvora.com/compare/fitbod-vs-strong-vs-hevy) ·
[Cal AI incelemesi](https://asoitis.com/case-studies/cal-ai)

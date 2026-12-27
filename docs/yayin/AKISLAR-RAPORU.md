# Akışların yenilenmesi: rapor

23 Aralık 2026 · dal `claude/flows-rebuild` · taslak PR https://github.com/barishizm/ATROX/pull/139

`main`'e birleştirilmedi, sunucuya ve mağazaya hiçbir şey gönderilmedi. Higgsfield'da 6 kredi harcandı (74,83'ün en çok yarısına izin
vardı). Akışların tek tek dökümü ve testleri [akislar.md](akislar.md), verilerin okuyanları [veri-haritasi.md](veri-haritasi.md),
kararlar `docs/DECISIONS.md` D1–D34.

## Akış akış ne değişti

| Akış | Önce | Sonra | Görüntü |
|---|---|---|---|
| Karşılama | Üç tanıtım sayfası, sonra zorunlu hesap | Cetveli çevir, örnek kişinin gerçek skorunu gör; "Hesabım var" aynı ekranda | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/welcome.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/welcome.jpg) |
| İlk kurulum | 12 soru, sonunda boş ekran | 10 kısa soru; günler, odak kaslar ve ağrı dokunarak seçilir; sonunda hazır bir hafta | [video](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/video/setup.mp4) · [program](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/onboarding-program.jpg) |
| Hesap | Uygulama görülmeden isteniyordu | En sonda "Kaydını koru", geçilebilir; misafirken girilen her şey hesaba taşınır | [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/onboarding-account.jpg) |
| Kalori hedefi | Yedi adım, gerekçesiz ve donuk bir sayı | Profil, kilo, günlük hareket ve antrenmandan hesaplanır; dökümü ve kaynakları ekranda; değişince nedenini yazar, geri alınır | [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/nutrition-target.jpg) |
| Yemek ekleme | Porsiyon değişmiyor, silinen geri gelmiyordu | Porsiyon cetveli, "Dünkü gibi", sayı yazıp ekleme, 8 saniye "Geri al" | [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/nutrition-add.jpg) |
| Kamera (fotoğraf ve barkod) | Kesintiden sonra donuyor, etikete odaklanamıyordu | Baştan yazıldı: odak, yakınlaştırma, fener, göndermeden geri alma, karanlık/bulanık uyarısı, her yiyecek ayrı düzeltilir | [video](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/video/photo2.mp4) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/nutrition-photo.jpg) |
| Haftalık kalori değerlendirmesi | Yoktu | Dört haftanın yemeğini tartıyla karşılaştırır, küçük bir düzeltme önerir; onaysız hiçbir şey değişmez | [video](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/video/checkin.mp4) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/nutrition-checkin.jpg) |
| Program | Günler ikinci kez soruluyor, gün adı programa yapışıyordu | Günler profilden gelir, odak kasa ek set | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/workout-create.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/workout-create.jpg) |
| iPhone Duo, açık ekran | Yeni kurulumun cetveli düğmenin arkasında kalıyordu | Soru solda, yanıt sağda; kamera ve düğmeleri yan yana | [kurulum](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/duo-kurulum-2.jpg) · [kamera](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/duo-kamera.jpg) |
| Set kaydı | Tek dokunuş | Tek dokunuş (`docs/BACKLOG.md` tablosu aynı) | [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/workout-live.jpg) |
| Antrenman özeti | "Bitti" ile kapanıyordu | Sıradaki gün ve bugünün protein durumu | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/workout-summary-1.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/workout-summary-1.jpg) |
| Skor ve analiz | Açık sayfa eski kalıyor, veri yoksa sıfır gösteriyordu | Yeni antrenmanı izler; veri yoksa seti o sayfada alır, çalışmayan kas için hareket önerir | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/analysis-muscle.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/analysis-muscle.jpg) |
| Koç | Hedef kiloyu ve odak kasları bilmiyordu | Sunucu tarafı yazıldı, bayrak kapalı (X18) | – |
| Kişi bul | Aynı davet üç sayfada | Doğrudan profil formu | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/profile-people.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/profile-people.jpg) |
| Profil ve ayarlar | Gün ve odak kas yoktu, ayarlar telefonla kayboluyordu | Düzenlenebilir; tema, dinlenme, bar ve plakalar hesabı izler | [önce](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/once/profile-edit.jpg) · [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/profile-edit.jpg) |
| Hatırlatma ve bildirimler | Hatırlatma yoktu, bildirim ilgili sayfayı açmıyordu | Kapalı gelen, suçlamayan hatırlatma; bildirim doğru sayfayı açar | [sonra](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar/sonra/profile-workout-settings.jpg) |

Değişmeyenler: hesap silme, dışa aktarma, engelleme, widget'lar, su ve şifre sıfırlama akışı.

## Kalori hesabının dayanağı

Atıf sayıları OpenAlex'ten (23 Aralık 2026); formüller, sınırlar ve "bizim seçimimiz" denen yerler `docs/BESLENME-BILIMI.md`'de.

1. Ainsworth 2011, antrenmanın enerjisi (7720 atıf)
2. Jensen 2013, AHA/ACC/TOS kılavuzu: en düşük kalori ve en büyük açık (3617)
3. Mifflin 1990, dinlenme enerjisi (3099)
4. Morton 2018, protein (1587)
5. Hall 2011, kilo değişiminin yavaşlaması (1403)

Hedef kadında 1200, erkekte 1500 kcal'in altına inmez; açık günde 750 kcal'i, kayıp haftada vücut ağırlığının %1'ini geçmez. 18 yaş
altında ve BMI 18,5'in altında açık verilmez. Ekranda bunların tahmin olduğu ve tıbbi tavsiye olmadığı yazar.

## Senin yapacakların

> Güncel tek liste: [tur3.md](tur3.md), "Senin yapacakların". Aşağıdaki eski hâlidir.

### Sunucu (önce staging, sonra prod)

1. X11: `schema_38` göçü ve üç işlev (`coach-chat`, `verify-purchase`, `appstore-notifications`).
2. X16: `schema_39` göçü, sonra uygulamada `ServerSchema.hasTrainingPlanColumns = true`. O zamana kadar antrenman günleri ve odak kaslar
   yalnızca telefonda durur; yeni telefonda yeniden girilir.
3. X18, X12: gizlilik sayfasını yayınla, `schema_40`'ı uygula, onay sürümünü uygulamada ve sunucuda birlikte artır, en son
   `COACH_SHARES_PLAN=true`.
4. X15: hareket kataloğu v3.

### Gerçek telefonda elle

1. Kamera (X17): etikette yakın odak, dokunarak odak, yakınlaştırma, fener, kamera açıkken gelen arama, kısa ABD barkodu (UPC-E).
2. Fotoğraftan kalori (X19): tarttığın beş öğünü çek ve karşılaştır.
3. Apple ve Google ile giriş, e-posta doğrulama bağlantısı, misafirken girilenlerin hesaba geçmesi.
4. Hatırlatma: açıp ertesi antrenman gününü bekle; o gün antrenman yaptıysan gelmemeli. Saat dilimini değiştirip yeniden bak.
5. İki telefonda ayarlar: birinde plakaları değiştir, diğerinde gör; sonra tersini yap.
6. iPhone Duo: katlarken kamera ve kurulum sayfaları.
7. Sandbox'ta satın alma ve geri yükleme.

## CI durumu

`0d04a6f` commit'inde PR'daki 17 kontrolün hepsi yeşil (iOS derleme, 692 uygulama birim testi, paket testleri, beş arayüz işi, veritabanı,
Edge Functions, ML, StrengthKit Linux, SwiftLint, gizli anahtar taraması, web). İkinci denemede geçen test yok; atlananlar yalnızca görüntü
çeken `ScreenTourUITests`. Yeniden görmek için: `gh pr checks 139`.

CI ve son incelemeler bu turda şunları yakaladı, düzeltildi: iki telefonda sonraki ayarın geri alınması, aramadan sonra "duraklatıldı"da kalabilen
kamera, elle yazılan barkodun yanıtının kaybolması, büyük yazıda kesilen düğmeler.

## Doğrulanamayanlar

- Gerçek kamera, gerçek yapay zekâ analizi, gerçek sunucu, bildirimlerin gerçek saatinde gelmesi. Simülatörde çizilmiş kare, örnek tahmin
  ve sahte servisler kullanıldı.
- Karanlık veya bulanık fotoğraf uyarısı yalnızca birim testinde görüldü.
- iPhone Duo ölçüleri uygulama içindeki deneme penceresinde bakıldı; katlama anı görülmedi.

## Bilinen eksikler

- Süreli hareketler (plank) kaydedilemiyor: sunucuda sütun istiyor (X6).
- Haftalık plan (hangi gün hangi antrenman) yalnızca telefonda durur.
- İki telefon, eşitlenmeden farklı ayarları değiştirirse sonuncusu kalır.

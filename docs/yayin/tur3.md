# Tur 3: altı saatlik cila

- Başlangıç: `1798055519` (23.12.2026 21:51:59 EET)
- Dal: `claude/polish-6h`, `origin/main` `b67dddf` üzerinden
- Taslak PR: https://github.com/barishizm/ATROX/pull/140
- Plan: 6. saat 03:52 (24 Aralık). 03:07'den sonra yeni iş yok; son kod gönderimi CI'a yer bırakacak kadar önce, rapor en son bir kez.

## Günlük

Süreler, işin commit edildiği anda başlangıçtan bu yana geçen dakikadır.

- **76 dk, kamera:** Yemek kamerası barkoda geçince uygulamayı donduruyordu; oturum artık arka kuyrukta kurulup değişiyor (ab9fe21).
- **102 dk, puanlar:** Bütün hareketlerin ölçeği yeniden ayarlandı. Squat, deadlift ve omuz press'te 5–8 tekrarlı setler %4–6 eksik
  sayılıyordu; ölçek ayarı da uygulamanınkinden farklı bir dağılımla yapılmıştı (D35, D36, D38).
- **102 dk, dil:** "gym-goers" / "salon kullanıcıları" yerine "lifters" / "ağırlık çalışanlar" (D37).
- **102 dk, yıpratma ve senkron:** Reddedilen satırlar sırayı tıkamıyor, metinler sunucu sınırına uyuyor, misafirin planı yarıda kalmıyor.
- **104 dk, beslenme:** Güvenli miktarın altındaki elle yazılmış hedef söyleniyor; su ve porsiyon düzeltmeleri kaybolmuyor.
- **109 dk, widget ve antrenman:** Widget haftalık planı kendi izliyor, iki kez dokununca iki antrenman başlamıyor.
- **110 dk, sunucu kodu:** İade edilen abonelik geri açılmıyor, koç kurulumda söylenen setleri ve biten hedefi atlıyor (deploy edilmedi).
- **112 dk, dil:** Kas listeleri cümle gibi okunuyor.
- **127 dk, açılış:** Maskot ilk açılıştan sonra 3,4–3,5 sn yerine 3,15–3,2 sn'de kalkıyor (simülatör; ilk 1,5 sn iOS'un kendi yüklemesi).
  Katalog önceden okunuyor; widget, model kontrolü ve Sağlık aktarımı ilk sayfadan sonra çalışıyor (D40).
- **128 dk, gece yarısı:** Canlı antrenman açıkken 00:00 geçti; tarih, gün şeridi ve sayfa kendiliğinden yenilendi.
- **135 dk, süreli set (X6):** Plank ve benzerleri saniyeyle yazılıyor; göç, senkron ve testler yazıldı, bayrak kapalı (D39).
- **135 dk, CI bulguları:** Aynı saniyede başlayan 30'dan çok antrenman geçmişte sayfalamayı durduruyordu. Kurulumdaki çift dokunuş koruması yavaş
  telefonda gerçek dokunuşu da yutuyordu; şimdi yalnızca sayfayı ikinci kez çeviren dokunuş sayılmıyor.
- **145 dk, küçükler:** Bir set iki rekor kırınca aynı satır iki kez yazıyordu. Antrenman açıkken Bugün'deki büyük düğme "Antrenmana dön" oldu.
  Dinlenme ayarları bir araya geldi, düğme yazıları tek biçimde.
- **147 dk, logo (senin isteğin):** Uygulama ikonu yeni logo; açık, koyu ve renkli ana ekran görünümleri var (D41).
- **154 dk, dönen logo (senin isteğin):** Açılışta maskot yerine logo; yüklenirken dönen yuvarlak yerine arka plansız logo dönüyor (D41).
- **155 dk, çökme:** Süreli set değişikliği sayı tuş takımının ± düğmesini çökertiyordu. Yayına çıkmadan CI yakaladı, düzeltildi.
- **163 dk, dinlenme haftası (yeni özellik):** Hedefi tutan her 4 hafta bir dinlenme hakkı kazandırır, en çok 2 birikir. Hastalıkta ya da
  tatilde kaçan hafta haftalık seriyi bozmaz, bir hak harcar. Geçmişten hesaplanır; sunucu ve ayar istemez (gerekçe ve araştırma: D42).
- **166 dk, yemek araması:** Listede olmayan yemekte yazılan ad kayboluyordu. Artık "Yazdığımdan tahmin et" ya da "Elle gir" o adla açılıyor.
- **172 dk, ilk kayıt (senin isteğin):** Yeni hesapta "Verilerin geri yükleniyor" yerine "Hesabın hazırlanıyor" ekranı var, en çok 6 saniye.
  Geri yükleme yazısı yalnızca sunucuda gerçekten veri bulununca çıkıyor.
- **176 dk, takvim ve saat dilimi:** Bütün ay takvimleri pazartesi başlıyor. +14 ve −10 saat dilimlerinde gün, hafta ve geçmiş tutarlı.
- **180 dk, kurulum:** Deneyim sorusundaki boş çubuk artık halter barı gibi görünüyor. İlk puan sayfasında son cümle düğmenin altında kalmıyor.
- **190 dk, başlamayan antrenman (ciddi):** Bir sette 100 tekrar yazan kişiye 101 öneriliyordu; bir set 100'den fazlasını tutamadığı için o günün
  antrenmanı bir daha hiç başlamıyordu. Öneri artık sınırı aşmıyor.
- **190 dk, yarıda kapatma:** Antrenmanın ortasında öldürülen uygulama setleri, süreyi ve dinlenme sayacını geri getiriyor. Yazılıp onaylanmamış sayı
  kayboluyordu, artık uygulamadan çıkarken kaydediliyor. Sıradaki harekete geçince sayfa o hareketin adından başlıyor.
- **190 dk, takılma:** Kas figürünün resimleri açılıştan birkaç saniye sonra ekranı yaklaşık çeyrek saniye tutuyordu; arka planda okunuyor.
- **194 dk, son küçükler:** VoiceOver boş ağırlıkta "0" yerine "Boş" diyor. Testler ve CI takibi senin isteğinle bırakıldı.

## Bitiş raporu

Çalışma 23 Aralık 21:52'de başladı, rapor 24 Aralık 01:10 civarında yazıldı. Altı saat dolmadan kapandı: sen testleri ve CI takibini bıraktırdın,
ben de yeni iş açmadım. Her şey `claude/polish-6h` dalında ve taslak PR'da (https://github.com/barishizm/ATROX/pull/140). `main`'e birleştirilen,
sunucuya yüklenen veya mağazaya gönderilen bir şey yok.

### Senin istediklerin

1. **Yemek kamerası.** Barkoda geçince uygulamayı donduran neden bulundu ve giderildi. Gerçek kamerayla denenmedi.
2. **Puanlar.** Bütün hareketlerin ölçeği yenilendi (aşağıda).
3. **"Gym goers".** İngilizcede "lifters", Türkçede "ağırlık çalışanlar".
4. **Logo.** Yeni ikon açık, koyu ve renkli ana ekran için hazır. Açılışta logo çıkıyor, yüklenirken arka plansız logo dönüyor.
5. **İlk kayıt.** Yeni hesap "Verilerin geri yükleniyor" yerine "Hesabın hazırlanıyor" ekranını görüyor.

### Puanlar: ne yanlıştı, ne değildi

İki gerçek hata vardı. Squat, deadlift ve omuz press'te 5–8 tekrarlı setler %4–6 eksik sayılıyordu; ölçek de uygulamanın kullandığından farklı bir
dağılımla ayarlanmıştı. İkisi de düzeldi (D35).

Bench örneğin ise hesap hatası değildi: 85 kg'da 80 kg × 4, düzeltmeden önce de sonra da 39. Laboratuvarda 1TM'si ölçülmüş, düzenli çalışan 16 erkek
grubu (yaklaşık 450 kişi) bu sayıyı destekliyor. Karşılaştırma sokaktaki insanlarla değil, düzenli ağırlık çalışanlarla. Puan sayfası artık herkes
sayıldığında on kişiden kaçını geçtiğini de yazıyor; bu bench orada 66 puana denk geliyor.

| 85 kg erkek, 28 yaş | Eski | Yeni |
|---|---|---|
| Squat 80 × 8 / 100 × 5 / 120 × 5 | 36 / 44 / 55 | 31 / 42 / 58 |
| Deadlift 100 × 8 / 120 × 5 / 160 × 5 | 38 / 44 / 64 | 34 / 42 / 70 |
| Omuz press 40 × 8 / 50 × 6 | 35 / 42 | 40 / 48 |
| Bench 80 × 4 / 80 × 8 | 39 / 48 | 39 / 52 |
| Barbell row 70 × 8 | 55 | 58 |
| Dumbbell omuz press 22 × 8 | 38 | 44 |

Orta ve üstü setler çoğunlukla yükseldi, hafif squat ve deadlift biraz düştü. Belirsizlik ağırlık çalışanlara göre yaklaşık ±9,5, herkese göre ±22 puan.

### Düzelenler

- **Başlamayan antrenman (en ciddisi).** Bir sette 100 tekrar yazan kişinin sonraki antrenmanı hiç başlamıyordu.
- **Kaybolan veri.** Yazılıp onaylanmamış set, su ve porsiyon düzeltmesi, aranan yemeğin adı ve misafirin planı artık kaybolmuyor. Sunucunun
  reddettiği bir satır arkasındakileri bekletmiyor.
- **Geçmiş.** Aynı saniyede başlayan çok sayıda antrenman listeyi durduruyordu; ay toplamları önce sıfır görünüyordu.
- **Antrenman ekranı.** Sıradaki hareket adından başlayarak açılıyor. Antrenman sürerken Bugün'deki düğme "Antrenmana dön" oluyor.
- **Hız (simülatör).** Açılış 3,4–3,5 sn'den 3,15–3,2 sn'ye indi. Açılıştan sonraki yaklaşık çeyrek saniyelik takılma gitti.
- **Tutarlılık.** Takvimler pazartesi başlıyor, dinlenme ayarları bir arada, düğme yazıları tek biçimde.
- **Sunucu kodu (yüklenmedi).** İade edilen abonelik geri açılmıyor; koç, kurulumda söylenen setleri ve biten hedefi atlıyor.

### Eklenenler

- **Dinlenme haftası.** Hedefi tutan her dört hafta bir hak kazandırır, en çok iki birikir. Kaçan hafta seriyi bozmak yerine bir hak harcar (D42).
- **Süreli hareketler.** Plank gibi hareketler saniyeyle yazılıyor. Sunucuda sütun açılana kadar kapalı (D39).

### CI durumu

`789b99e` commit'inde bütün kontroller yeşildi. Sonraki commit'lerin sonucuna, isteğin üzerine bakılmadı; birleştirmeden önce PR sayfasından bak.
Yeni testler yazıldı ve derlendi, yerelde çalıştırılmadı.

### Doğrulanamayanlar

- Gerçek telefon: kamera, açılış hızı, canlı antrenmanın ilk açılışı (simülatörde yaklaşık 1 sn).
- Gerçek hesap açma ve "Hesabın hazırlanıyor" ekranı.
- Çevrimdışı deneme yarım kaldı. Sunucuya ulaşamayan kopyada Bugün, Beslenme ve Profil açıldı; Koç, Sosyal ve kayıt sonrası eşitleme denenmedi.
- Gerçek yapay zekâ yanıtı, satın alma, bildirimler ve göçlerin gerçek sunucuda çalışması.
- Çok uzun geçmişle hız ve widget'ların gece yarısı yenilenmesi.

### Bilinen küçük eksikler

- Canlı antrenmandaki rekor etiketi, uygulama kapatılıp açılınca listeden kayboluyor; özet doğru.
- Haftalık plan yalnızca telefonda duruyor.
- "Hacim" dumbbell'in tekini sayıyor, vücut ağırlığını saymıyor. Kural senin kararın (X9).

### Senin yapacakların (tek liste, sırayla)

> 27 Aralık 2026: 7, 8, 9 (prod'da), 10 ve 13 (demo hesabı hariç) ile 14 (depoda) yapıldı; 11 ve 12'nin kodu hazır, prod ayarları kaldı.
> Kalanın ayrıntısı `docs/BLOCKED.md`'de.

Bu liste `AKISLAR-RAPORU.md` ve `YAYIN-DURUM.md` içindeki eski listelerin yerine geçer. X numaraları `docs/BLOCKED.md`'de.

**Önce telefonda (yaklaşık yarım saat)**

1. Bu dalı kendi iPhone'una kur. Yemek kamerasını aç, barkoda geç, geri dön. Yakın odak, fener ve kamera açıkken gelen aramaya da bak (X17).
2. Yeni bir hesap aç: "Hesabın hazırlanıyor" görünmeli, "geri yükleniyor" yazısı çıkmamalı. Apple ve Google ile girişi, e-posta bağlantısını ve
   misafirken girdiklerinin hesaba geçtiğini de dene.
3. Bir antrenmanı baştan sona yap; ortasında uçak modunu aç, bitince kapat ve verinin eşitlendiğine bak.

**Birleştirme**

4. PR'daki kontroller yeşilse taslağı kaldırıp `main`'e birleştir. Depoya Vercel bağlı: birleştirme siteyi kendiliğinden yayınlayabilir.
5. Site ve gizlilik sayfası yayında mı bak, değilse yayınla (X4). Metinleri bir hukukçuya göster.

**Sunucu (her adım önce staging, sonra prod)**

6. Staging projesi `catalog_versions` için 404 veriyordu; duraklatılmış mı bak (X1).
7. Göçleri sırayla uygula: `schema_38`, `schema_39`, `schema_40`, `schema_41`.
8. `coach-chat`, `verify-purchase` ve `appstore-notifications` işlevlerini yükle (X11).
9. Hareket kataloğu v3'ü yükle (X15).
10. Uygulamada `ServerSchema.hasTrainingPlanColumns` ve `hasSetDuration` bayraklarını `true` yap (X16, X6). Eski profiller bir kez "bekliyor"
    olarak işaretlenmeli; istersen bu iki işi ben yaparım.
11. Koç onayının sürümünü uygulamada ve sunucuda (`COACH_AI_CONSENT_VERSION`) birlikte artır, en son `COACH_SHARES_PLAN=true` yap (X12, X18).
12. Kullanıcı bildirimlerinin (`reports`) sana ulaşacağı bir yol kur (X13).

**App Store**

13. Uygulama kaydını, iki aboneliği (yıllık $39.99 ve 7 gün deneme, aylık $9.99), bildirim adresini ve demo hesabını aç (X3).
14. Gerçek uygulama kimliğini `web/u/index.html`'e yaz ve siteyi yeniden yayınla (X14).
15. Mağaza görüntülerinde ve sitede eski ikon veya açılıştaki maskot kaldıysa yenile.
16. TestFlight'ta satın almayı, geri yüklemeyi, deneme hatırlatmasını ve antrenman bildirimini dene.
17. Tarttığın beş öğünü fotoğrafla ve tahminle karşılaştır (X19).
18. `docs/APP-STORE-LISTING.md` metinleriyle incelemeye gönder.

**Zamanı olunca**

19. "Hacim"in neyi sayacağına karar ver (X9).
20. 22 Aralık'tan önceki leg press, hack squat ve calf press setlerin iki tarafın toplamıysa yarıya indir (X5).
21. iPhone 14 simülatöründeki hesabında kalan üç "Upper A" denemesini sil (X10).

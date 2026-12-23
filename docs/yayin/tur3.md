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

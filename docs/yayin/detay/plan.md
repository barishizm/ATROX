# Detay turu (3 saat)

Başlangıç (`date`): **Mon Dec 28 20:26:46 EET 2026** · dal `claude/details-3h` (`origin/main` = `84660d6c`)
En erken bitiş: 23:26:46 EET. Yeni özelliğe son başlama: 22:56.

## Araştırma (28 Aralık 2026)

- **Toparlanma haritası kategorinin beklenen özelliği.** Fitbod her kas için %0–100 veriyor ve bunu ısı haritasında gösteriyor
  ([Fitbod yardım](https://help.fitbod.me/hc/en-us/articles/360006269014-Muscle-Recovery)); Jefit de aynısını yapıyor
  ([Jefit](https://www.jefit.com/features/muscle-recovery)). ATROX'ta kas verisi var, "bugün hangi kas hazır" cevabı yok.
- **Bilim:** tükenişe yakın setler toparlanmayı 24–48 saat uzatıyor ([Morán-Navarro 2017](https://pubmed.ncbi.nlm.nih.gov/28965198/));
  hacim, alt vücut ve çok eklemli hareketler süreyi uzatıyor ([derleme, 2024](https://pubmed.ncbi.nlm.nih.gov/38689583/)).
  Kişiye özel kesin yüzde veren bir çalışma bulamadım: ekranda "tahmin" denir, ağrı ve sakatlık hakkında bir şey söylenmez.
- **Haptik:** Apple titreşimin anlamına göre, seyrek ve kapatılabilir olmasını istiyor
  ([HIG](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)); özel desenler önemli anlara saklanır
  ([WWDC21](https://developer.apple.com/videos/play/wwdc2021/10278)). iOS 27'ye özgü yeni bir kural bulamadım.
- **Beslenme:** MacroFactor'da en çok övülen şey ham tartı yerine kilo eğilimi (karşılaştırma yazıları; çoğu rakiplerin blogu, zayıf kaynak).
- **Gelir:** RevenueCat alışkanlık yapan özelliklerin satışa yardım ettiğini söylüyor ama ölçüm değil, varsayım
  ([rapor](https://www.revenuecat.com/state-of-subscription-apps-2026/)).
- Reddit başlıklarına ulaşamadım; "kullanıcı şikâyeti" başlığı bu yüzden ikinci el.

## Adaylar (fayda ÷ iş)

| Sıra | Özellik | Her gün neden açılır | Pro | İş | Karar |
|---|---|---|---|---|---|
| 1 | **Kas toparlanması** | "Bugün ne çalışabilirim?" | Kas başına yüzde ve hazır olma zamanı | Orta | Yap |
| 2 | **Titreşim dili** (özel desenler, ayarda aç/kapa) | Set, rekor, dinlenme sonu elde hissedilir | – | Küçük | Yap |
| 3 | **Kalori ve su widget'ı** (su düğmesi) | Uygulamayı açmadan günün durumu | – | Orta | Yalnızca ilk ikisi bitip vakit kalırsa |
| 4 | **Kilo eğilimi** (günlük oynama ayıklanır) | Sabah tartısı | – / hedefe varış tarihi | Orta | Yapılmaz: haftalık ortalama ve haftalık bakış aynı soruyu zaten cevaplıyor |
| 3b | **Fotoğraf karşılaştırma** (öncesi / sonrası) | Yeni fotoğraf çekmenin sebebi | – | Küçük | Yap: fotoğraflar vardı, karşılaştırma yoktu. Ayrı fotoğraf uygulamalarının ana özelliği bu ([örnek](https://apps.apple.com/us/app/-/id6758411454); mağaza metni, zayıf kaynak) |
| 3c | **Rekor defteri** | "Geçen aydan beri neyi geçtim?" | – | Küçük | Yap: rekor yalnızca antrenman özetinde bir kez görünüyordu. Hevy rekorları hareket hareket gösteriyor ([yardım](https://help.hevyapp.com/hc/en-us/articles/35382889578135)); hepsini bir arada gösteren bir sayfa bulamadım |
| – | Dünkü öğünü tekrar etme | – | – | – | Zaten var (boş öğüne yemek eklerken önceki öğün önerilir) |
| 5 | Apple Watch | Bileklikten kayıt | – | Çok büyük | KARARLAR §6: v1.x |
| 6 | Uyku ve nabızla hazır olma puanı | Sabah bakılır | Evet | Büyük | Yeni sağlık izni ve hukuk metni ister; yapılmaz |
| 7 | Sosyal akış | Arkadaşlar | – | Büyük | Bayrak kapalı, kullanıcı tabanı yok |

## İlerleme

- **Kas toparlanması bitti.** Analiz › Kaslar'da Güç/Toparlanma geçişi ve yanan figür, Bugün'de günün kasları, gün sayfası,
  kas sayfası, antrenman özeti, Pro kapısı ve satış ekranı. Hesap: `docs/ANTRENMAN-MANTIGI.md`.
- "Bir gün seç" başlığının altındaki aynı anlamlı satır silindi.
- **Titreşim dili bitti.** Ana anlara özel desenler (Core Haptics), Ayarlar › Tercihler'de aç/kapa. Simülatör titremez: desenlerin elde
  nasıl hissettirdiği gerçek telefonda denenmedi.
- **Kalori ve su widget'ı bitti.** Küçük, orta ve Kilit Ekranı boyları. "+" uygulamayı açmadan bir bardak su ekler, Kamera kamerayı açar.
  Su günlüğe uygulama öne gelince, içildiği saatle yazılır; XP ve Apple Sağlık da o anda sayar.
- **Fotoğraf karşılaştırma bitti.** Aynı pozun iki fotoğrafı üst üste, aradaki çizgi parmakla kayar; altında iki gün ve kilo farkı.
  Analiz › Vücut ve Vücut ölçüleri'nden açılır. Fotoğraflar telefondan çıkmaz, paylaşma düğmesi yok.
- **Rekor defteri bitti.** Her hareketin en iyisi tek sayfada, son 30 günde geçilenler üstte; Ağırlık / Tah. 1TM geçişi, paylaşma kartı.
  Geçmiş, Analiz › Gelişim ve Profil'den açılır.
- **Titreşim, ikinci tur:** silme (söner) ve geri alma (tersi) kendi desenini aldı ve silinebilen her şeyde çalar: antrenman, set, hareket, gün,
  program, kardiyo, yemek, su, hedef, koç konuşması. Sıralama, favori yıldızı, plaka ve program sayaçları, kopyalama da artık sessiz değil.
- **Kaydırarak silme görünür oldu:** beyaz vurgu rengi sistemin kırmızısını eziyordu, çöp kutusu beyaz üstüne beyazdı. Sekiz listede koyu kırmızı.
- **Set tuş takımı** hareketin ilk setlerini yarım kesmiyor. Önden bakışta boyun dibine dokununca "Orta sırt" seçilmiyor.
- **Boş hesap:** hiç antrenmanı olmayana Haftalık özet "Yeniden başla" değil "İlk antrenmanın" diyor; Toparlanma'da boş skor çizgisi yok.
- **Giriş formları** klavye açık gelir, e-posta biliniyorsa imleç şifrededir.
- **Ayrıntılar:** sayı formlarında klavyenin üstünde önceki/sonraki alan ve kapat; satırın her yeri yazmayı başlatır; yeni yemek ad
  alanından açılır. Kas grafiğinde "−3, −2" yerine tarih. Geçmiş antrenmanda setler yalnızca düzenlerken düğme. Grafik yazıları
  birbirine değmiyor, en üst seviyede çubuk dolu, dinlenen kasın çubuğu dolu görünmüyor.
- **Elle gezerken bulunanlar:** ısınma seti eklenince dinlenme sayfası ve Kilit Ekranı 3. sete "7/7" diyordu, artık "3/3" (ısınmalar ayrı
  sayılır). Sayı alanına girince eski sayı seçili gelir, yazılan üstüne yazar (tartıda "61"in arkasına yazınca "616" oluyordu). Öğündeki yemek miktarını da yazar (215 g). Yeni telefonda geçmiş antrenman sürerken senkronla
  gelirse ilk setin kilosu diğer setlere geçmiyordu, her set yeniden yazılıyordu; artık geçiyor (demo hesabında görüldü, gerçek senkronla denenmedi). Menülerde silme simgesi de kırmızı. Kesme işareti ve eksi, bakılan ekranlarda doğru karakter.
- **`main`'den gelen dört kırmızı test düzeltildi** (#159'un CI'ı kırmızıyken birleşmiş):
  - Yalnız yemek kaydeden kişide seri dondurma hakkı iki kez sayılıyordu (4 yerine 8). Kural: ayda 4, beşinci boş gün bozar.
  - Takvimde Pazar'a dokununca iOS 26'da haftanın Pazartesi'si seçiliyordu, yemek yanlış güne yazılıyordu. Hafta artık telefonun
    bölgesine göre başlar. Bu Mac'te iOS 26 yok; düzeltmeyi CI doğrular. Takvim ayrıca her dokunuşta 21 punto zıplıyordu, o da durdu.
  - Görünmeyen "+0" yazısı ve kurulumdaki görünmeyen geri düğmesi ekran okuyucuya açıktı.

## Kısa rapor

**Yeni özellikler (hepsi TR/EN, boş ve hata durumlarıyla, birim testli):**

1. **Kas toparlanması** – hangi kas dinleniyor, hangisi hazır. Hazır olma zamanı Pro'da.
2. **Titreşim dili** – set, rekor, dinlenme sonu, hedef, seviye, su, silme ve geri alma ayrı hissedilir; Ayarlar'dan kapanır.
3. **Kalori ve su widget'ı** – uygulamayı açmadan su ekler.
4. **Fotoğraf karşılaştırma** – öncesi ve sonrası, parmakla kayan çizgi.
5. **Rekor defteri** – her hareketin en iyisi, son geçilenler üstte.

**İnce detay:** ana ekranlar iki dilde gezildi, temel akışlar (antrenman, dinlenme, yemek, su, program, koç, geçmiş) elle denendi; bulunan
hatalar yukarıda. `main`'den gelen dört kırmızı test de düzeltildi.

**Sunucu:** hiçbir özellik sunucu gerektirmedi; göç, yeni bayrak veya yeni izin yok.

**Doğrulanmayanlar:**

- Titreşimler gerçek telefonda denenmedi (simülatör titremez). Beğenilmeyen desen `HapticMoments.swift`'te tek yerden değişir.
- Toparlanma süreleri bir tahmindir; kişiye özel kesin yüzde veren bir çalışma bulunamadı.
- Kilit Ekranı widget'ları ve iPad / iPhone SE düzeni gözle bakılmadı, yalnızca iPhone 14.
- Kayıt testi yavaş CI makinesinde iki kez düştü: iOS'un "güçlü şifre" balonu geç açılıp yazılanı yutuyordu. Uygulama elle denendi, doğru;
  test yardımcısı artık balonu her denemede kapatıyor.
- Drop setli harekette dinlenme sayfasının set sayısı listedeki numarayla uyuşmayabilir; dokunulmadı.
- Testler yerelde koşmadı; sonuç taslak PR'ın CI'ındadır (#160). Birleştirme, sürüm ve yükleme yapılmadı.

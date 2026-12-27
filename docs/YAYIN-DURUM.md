# Yayın çalışması durumu

- Başlangıç: `1797982217` (2026-12-23 01:30 EET)
- Dal: `claude/release-mission` (origin/main c8a822d üzerinden)
- Higgsfield: başlangıç kredisi 74,83; üst sınır 37,4. Harcanan: 6 (kurulumun 12 fotoğrafı, 23 Aralık 2026)
- "Önce" görüntüleri: [`docs/yayin/once/`](https://github.com/barishizm/ATROX/tree/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/once) (43 ekran, iPhone 14, EN, koyu)

## Bitiş raporu

Süre kanıtı: başlangıç `1797982217` (01:30 EET). `date` çıktısı `Wed Dec 23 13:31:08 EET 2026`; aradan 43.251 saniye, yani 720 dakika
(12 saat) geçti.

Bütün iş taslak PR'da: https://github.com/barishizm/ATROX/pull/138 (`claude/release-mission`). `main`'e birleştirilmedi, sunucuya
ve mağazaya hiçbir şey gönderilmedi. Higgsfield harcaması o görevde 0 kredi.

### Yapılanlar

Önce/sonra: [antrenman](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/karsilastirma-1-antrenman.jpg) · [skor, profil, ödeme](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/karsilastirma-2-skor-ve-profil.jpg) ·
[beslenme, paylaşım, hareket](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/karsilastirma-3-diger.jpg). Bütün ekranlar: [`once/`](https://github.com/barishizm/ATROX/tree/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/once) ve [`sonra/`](https://github.com/barishizm/ATROX/tree/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/sonra). "Sonra"
görüntülerindeki örnek veri mağaza için yeniden hazırlandı; bu yüzden sayılar "önce" ile aynı değil, karşılaştırılacak olan tasarım.

1. **Bozuk olanlar.** Geri alınan silmenin yeniden silinmesi, senkron sırasında biten antrenmanın takılan setleri, çıkış–girişte silinen
   haftalık plan, sıçramadan sonra donan skor, hafif haftadan sonra düşmeyi sürdüren hedef, yanlış hesaba yazılan abonelik, engellenen
   kişinin engeli kaldırabilmesi, yuvarlamadan doğan sahte rekorlar, gram alanında kendiliğinden beliren "1". Dört
   bağımsız kod incelemesi yapıldı; tamamı düzeltilmeyen bulgular "Bilinen eksikler"de.
2. **App Review.** Koç onayında DeepSeek'in adı, hesapsız satın alma, Hakkında'da destek/gizlilik/koşullar, 16 maddelik ret riski
   denetimi (`YAYIN-KONTROL.md`, P103).
3. **İlk gün.** Kurulum ilk Güç Skoru'yla bitiyor, Pro bir kez ve kapatılabilir biçimde öneriliyor.
4. **Antrenman.** Çizilen onay işareti, büyük dinlenme ekranı ve plakalar, sayan toplamlı özet, skor değişimi, dört paylaşım kartı.
   Set kaydetmek hâlâ tek dokunuş.
5. **Geri getiren özellikler.** Hareket hedefi, ay ve yıl hikâyesi, yeni widget'lar, canlı maskot, sayfa ve düğme hareketleri
   ("Hareketi Azalt" ayarına uyar).
6. **Ödeme sayfası.** Düğme hep görünür, denemenin hangi gün ne yaptığı yazılı, bitmeden iki gün önce hatırlatma.
7. **iPhone Duo.** Açık ekranda yan menü, iki sütunlu Bugün ve Kaslar.
8. **Mağaza.** İki dilde sekizer görüntü (`docs/yayin/magaza`), iki tanıtım videosu, metinler ve inceleme notları
   (`docs/APP-STORE-LISTING.md`). Videolar Git'te değil, yalnızca senin Mac'inde: `docs/yayin/video`.

### Kararlar

Hepsi gerekçesiyle `docs/DECISIONS.md` C1–C48. Senin önceki kararını değiştirenler ve en çok fark edilecekler:

- **Uygulama Antrenman'da açılıyor** (Kalori'de bırakan için Kalori'de). Sekme sırası aynı. Geri almak için `AppTab.start` `.nutrition`
  dönsün. (C19)
- **Kurulumda bir hareketin en iyi seti soruluyor**; önceki "sorulmaz" kararının tersi, atlanabilir. (C1)
- **Hafta her bölgede pazartesi başlıyor.** (C42)
- **Hareket adları Türkçe uygulamada da İngilizce**; onayladığın P026 kararı uygulandı, Türkçe adla arama çalışıyor. (C23)
- **Fotoğraf ve Gece paylaşım kartı ücretsiz, Kaslar ve Şeffaf Pro.** (C12)

### CI

**Son commit için CI sonucu bu rapor yazılırken belli değildi.** Son tamamlanan koşuda (`57ae01b`) 16 kontrolün 15'i yeşildi. Kırmızı olan
erişilebilirlik denetimi tek bulgu verdi: skoru olmayan profil kartındaki "—" sayfanın altta solan kısmında silik kalıyordu. Kart
`df7bd17` ile düzeltildi ve simülatörde ekran okuyucu metnine bakıldı, ama denetimin geçtiği görülmedi. Birleştirmeden önce PR'daki
kontrollere bak:

```bash
gh pr checks 138
```

Testleri yerelde koşmadım. Silinen her test satırına tek tek bakıldı: hiçbir test, sınır veya bütçe gevşetilmedi. Beklentisi değişen
testler, davranışı bilerek değiştirilen yerler (ilk skor sorusu, pazartesi haftası, tam sayı hacim, grama kadar saklanan ağırlık). Yavaş
erişilebilirlik denetimi kendi makinesine ayrıldı; oruç testinde sayfa kayarken yapılan sorgu düzeltildi.

### Doğrulanamayanlar

- **Gerçek iPhone Duo ve Duo simülatörü.** Ölçüler uygulama içindeki deneme penceresiyle bakıldı; katlama anı görülmedi. Xcode'un Duo
  için sunduğu beceri dosyaları da senin onayını istediği için alınmadı (`xcrun agent skills export`).
- **Gerçek satın alma, geri yükleme, bildirimler, gerçek sunucu.** Hepsi sahte servislerle veya testle denendi. `schema_38` göçü yalnızca
  CI'daki veritabanında koştu.
- **Gerçek telefon.** Hız ve kare akışı ölçülmedi; bakılan her şey iPhone 14 simülatörü.
- Elle bakılmayanlar: renkli (tinted) ana ekranda widget'lar, Dynamic Island'ın açık hâli, 3B figürlü paylaşım kartı, hedefe ulaşma
  kartı ve rekor konfetisi, orucun erken bitirme uyarısı, 16 yaş altı hesap silme sayfası, büyük yazıda ay/yıl hikâyesi.
- Silinen günü geri almanın gün bilgisini koruması gerçek senkronla denenmedi; testi yazıldı.

### Bilinen eksikler

- Kişi bul sayfasında yalnızca katılma kartı var; bazı hareket fotoğraflarının kalitesi düşük; ödeme sayfasında sekme çubuğu duruyor.
- Bir sayfa (sheet) açıkken gelen bildirim bağlantısı o sayfanın arkasında açılıyor.
- Süreli hareketler (plank gibi) kaydedilemiyor; sunucuda yeni sütun istiyor (X6). "Hacim"in neyi saydığı senin kararın (X9).

### Senin yapacakların (sırayla)

> Güncel tek liste: [yayin/tur3.md](yayin/tur3.md), "Senin yapacakların". Aşağıdaki eski hâlidir.

1. PR'a bak, CI yeşilken `main`'e birleştir. Depoya Vercel bağlı: birleştirme siteyi ve yeni gizlilik sayfasını kendiliğinden
   yayınlayabilir, buna hazır değilsen önce Vercel'de otomatik yayını kapat.
2. (Prod'da yapıldı, 27 Aralık 2026) 38–41 göçleri, `coach-chat`, `verify-purchase`, `appstore-notifications` ve Apple ile giriş.
   Staging "restoring" durumunda takılı olduğu için kullanıcı onayıyla atlandı; açılınca aynı göçler, işlevler ve katalog oraya da
   gider. `ServerSchema` bayrakları 27 Aralık 2026'da açıldı (BLOCKED X6, X16). Kalan: koç onayının sürümü (X12, X18), Apple anahtarı (X21), SMTP ve
   Pro plan (X22).
3. (Prod'da yapıldı, 27 Aralık 2026) Hareket kataloğu v3 (X15).
4. App Store Connect: metinler, görüntüler, iki abonelik (yıllık $39.99 ve 7 gün deneme, aylık $9.99; Türkiye ₺799,99 / ₺149,99),
   bildirim adresi ve 174 ülke (Çin ana karası hariç) 27 Aralık 2026'da taslağa girildi. Gizlilik yanıtları yayınlandı; yaş (16+), içerik
   hakları ve tıbbi cihaz (hayır) beyanları girildi, Mac'te yayın kapalı. DAC7 yanıtını kullanıcı girdi (kişisel hizmet
   yok). Kalan: derleme seçimi, demo hesabı (X3).
5. Siteyi ve gizlilik sayfasını yayınla (X14, X4); gerçek uygulama kimliği `web/u/index.html`'de yazılı.
6. Hukuk metinlerini bir hukukçuya göster (`YAYIN-KONTROL.md`, P101) ve kullanıcı bildirimlerinin sana ulaşacağı bir yol kur (X13).
7. TestFlight: kendi telefonunda bir antrenmanı baştan sona yap; satın almayı, geri yüklemeyi ve deneme hatırlatmasını sandbox'ta dene.
8. `docs/APP-STORE-LISTING.md` metinleri, görüntüler ve videolarla incelemeye gönder.

## Denetim bulguları (23 Aralık, 02:00)

Kod tabanı ve görünüm iyi durumda; açık yaralar şunlar:

1. **İlk gün "vay" anı yok.** Kurulum rızalardan sonra boş kalori sayfasına düşüyor. Ürünü ayıran Güç Skoru görülmüyor.
   Pro da ilk gün hiç anlatılmıyor (denemelerin büyük kısmı ilk gün başlıyor: RevenueCat 2026).
2. **Ödeme duvarı:** satın alma düğmesi ilk ekranda görünmüyor, denemenin nasıl işlediği anlatılmıyor.
3. **Koç onayı** alıcıyı "üçüncü taraf bir yapay zekâ hizmeti" diye geçiyor; 5.1.2(i) için adı (DeepSeek) ilk ekranda olmalı.
4. **Antrenman özeti** en değerli an ama düz bir kutu listesi: skor değişimi yok, paylaşım yok, kutlama yok.
5. **Maskot** hareketsiz bir resim; yalnızca zıplıyor.
6. **Hedef yok** (ör. "bench 100 kg") ve geriye bakış yok (ay/yıl özeti): geri getiren iki özellik eksik.
7. iPhone Duo hiç denenmedi; yalnızca dikey kullanım, tek sütun.
8. P026: 5 harekette talimat boş; Türkçe adların kalitesi gözden geçirilmedi.
9. Mağaza görüntüleri ve tanıtım videosu yok (P103).

## Yol haritası (öncelik sırasıyla)

- [x] S1 Senkron: geri alınan silme bir sonraki senkronda yeniden siliniyor (veri kaybı)
- [x] S2 İkinci hesaptan yenilenen abonelik eski hesaba yazılıyor (göç)
- [x] S3 Koç cevabını erken durdurmak kotayı iade ediyor, maliyeti gizliyor
- [x] S4 Engellenen kişi engeli kaldırabiliyor (göç)
- [x] S5 İlerleme motoru hafif haftadan sonra ağırlığı düşürmeyi sürdürüyor
- [x] S6 İlk koç mesajını durdurmak/yeniden denemek konuşmayı bölüyor
- [x] S7 Senkron sürerken biten antrenmanın setleri "başarısız" kalabiliyor
- [x] S8 Paylaşılan haftalık antrenman sayısı yanlış (göç)
- [x] S9 Ödeme ek süresinde "Geri yükle" sunucudaki Pro'yu düşürebiliyor
- [x] A1–A15 App Store ret riski denetimi (16 bulgu; 13'ü düzeltildi, kalanı kullanıcı işi)

- [x] R1 Koç ve yemek onayında alıcının adı; P101 metinleriyle uyum
- [x] R2 Kurulum sonu: ilk Güç Skoru (tek hareket, atlanabilir) → skor açılışı → Pro teklifi (kapatılabilir)
- [x] R3 Ödeme duvarı: düğme hep görünür, deneme zaman çizelgesi, deneme bitmeden hatırlatma, ücretsiz/Pro karşılaştırması
- [x] R4 Canlı maskot: göz kırpan, bakan, tepki veren; her yerde aynı bileşen
- [x] R5 Antrenman özeti: kutlama, sayaçlar, skor değişimi, paylaşım
- [x] R6 Hareket hedefi: hedef kilo, ilerleme, tahmini tarih (tahmin Pro)
- [x] R7 Yıl/ay özeti: hikâye biçiminde, paylaşılabilir
- [x] R8 Canlı antrenman: hareket, dinlenme halkası, set bitişi
- [x] R9 Sekme, düğme ve sayfa geçişleri; grafik çizimi ve seçim
- [x] R10 iPhone Duo: açık ve kapalı ekran
- [x] R11 P026 eksikleri
- [x] R12 Boş/yükleniyor/hata durumları, büyük yazı, açık görünüm, TR turu
- [x] R13 Widget'lar ve kilit ekranı
- [x] R14 Mağaza görüntüleri, tanıtım videosu, inceleme notları
- [ ] R15 Güvenlik, senkron ve çökme taraması ve taslak PR tamam; son commit için CI sonucu bekleniyor

## Günlük

- 01:59 (29. dk) İlk skor adımı, skor açılışı, yeni ödeme ekranı, hesapsız satın alma, deneme hatırlatması. Ret riski denetimi
  (ayrı ajan) 16 bulgu verdi: ayarlardan onaysız izin, eksik onay metinleri, bozuk davet metni, eksik fotoğraf izni,
  "sınırsız" iddiası, uyku vaadi, kaynak bağlantıları, oruç uyarısı düzeltildi.
- 02:04 (34. dk) Güvenlik/senkron denetiminin 9 bulgusu düzeltildi (sunucu kısmı göç olarak yazıldı, dağıtılmadı: BLOCKED X11).
- 02:15 (45. dk) Canlı maskot: 12 pozun hepsi katmanlara ayrıldı, saat tabanlı hareket (kırpma, bakış, tekrar, ısırık, horlama, alev).
- 02:22 (52. dk) Antrenman özeti yeniden yazıldı (sayan toplam, skor değişimi, alt düğmeler) ve dört stilli paylaşım kartı.
- 02:31 (60. dk) Hareket hedefi: Bugün sayfasında kart, skor sayfasından kurma, özetten kutlama, Pro tahmin tarihi. Yolda bulunan iki hata düzeltildi: Bugün'deki skor eski kalıyordu; ilk açılışta her gün aynı fotoğrafı alıyordu.
- 02:39 (68. dk) Bağımsız inceleme 13 bulgu verdi, 13'ü de düzeltildi: silinen deneme hatırlatması, yanıltıcı ilk skor ve skor değişimi, görünmeyen maskotun çizmeyi sürdürmesi, büyük yazıda bozulan ödeme tablosu, paylaşımda takılma, Türkçe metinler.
- 02:48 (77. dk) Yıl ve ay özeti: kendi ilerleyen 8 sayfalık hikâye, paylaşım kartı, Bugün'de davet, Geçmiş'te düğmeler. Hacim toplamları artık tam sayı.
- 02:52 (82. dk) Canlı antrenman: çizilen onay işareti, satırdan geçen ışık, biten harekette tik, büyük dinlenme ekranı (halka, sıradaki set, takılacak plakalar), son üç saniyede dokunuş.
- 03:03 (93. dk) Geçişler: açılış maskotu ilk sayfaya bağlanıyor, fotoğraflı kartlar sayfaya büyüyor, sekmeler yandan geliyor, grafikler çizilerek açılıyor, takvimde güne dokunulabiliyor. Uygulama Antrenman'da açılıyor.
- 03:27 (116. dk) iPhone Duo: açık ekranda yan menü, iki sütunlu Bugün ve Kaslar, setlerin yanında duran dinlenme sayacı. Duo simülatörü izin penceresi cevapsız kaldığı için ölçüler uygulama içi deneme penceresiyle bakıldı; gerçek Duo'da ve katlama anında doğrulanmadı. Hazır programlardaki 12 hareketin (Squat dahil) eksik resmi pakete eklendi; geniş ekranda takvimin eksik çizilen haftaları düzeltildi.
- 03:30 (119. dk) Hareket kataloğu v3: beş eksik talimat yazıldı, en çok görülen adlar sadeleşti, Türkçe uygulamadaki karışık adlar onaylı karara uygun olarak İngilizceye döndü (Türkçe adlarla arama sürüyor).
- 03:49 (138. dk) Boş sayfalar maskotla ve bir sonraki adımla açılıyor; hareket, gün, özet ve paylaşım kartında düz çizim yerine 3B figür. Profil'deki Güç Skoru ilk açılışta boş kalıyordu, düzeltildi. Çok büyük yazıda bölünen satırlar (Bugün, Ayarlar, kütüphane, özet düğmeleri) düzeltildi. 44 ekran Türkçe ve açık görünümde gezildi.
- 03:54 (143. dk) Widget'lar: günün fotoğrafıyla üç boy "Bugünkü antrenman", haftaya göre değişen maskot, orta boy ve kilit ekranı için Güç Skoru; canlı etkinlikte akan dinlenme çubuğu ve set çizgileri. Ana ekranda ve kilit ekranında bakıldı; renkli (tinted) ana ekran görünümü denenmedi.
- 04:06 (155. dk) Mağaza görüntüleri (R14) yarım: `-debug-showcase` örnek verisi ve ham kareleri iki dilde çeken `tools/store/shoot.sh` hazır. Koçun öneri kartında "Uygula" artık tek başına geniş, "Düzenle" ve "Reddet" altında yan yana. Kullanım sınırı dolduğu için burada duruldu. R14'ten kalan: başlıklı çerçeveler (1320×2868, TR/EN), tanıtım videosu, `docs/APP-STORE-LISTING.md` güncellemesi, P103 öz denetimi. İki bağımsız inceleme (hedefler/özet/widget'lar ve canlı antrenman/geçişler/yerleşim) rapor vermeden durduruldu; yeniden başlatılmalı. R15, taslak PR ve bitiş raporu yapılmadı; testler hiç koşmadı.
- Bağımsız incelemeler (hedef, özet, widget'lar; canlı antrenman, geçişler, yerleşim) yeniden çalıştırıldı ve bulguları düzeltildi; ayrıntı DECISIONS C26–C28 ve commit geçmişinde.
- 535–562. dk Mağaza: iki dilde 8'er görüntü (1320×2868), iki tanıtım videosu (21 sn), yenilenen metinler ve inceleme notları. Taslak PR açıldı: https://github.com/barishizm/ATROX/pull/138. İlk CI koşusunda çıkan paket, uygulama ve kurulum testleri düzeltildi.
- 562–586. dk İkinci bağımsız incelemenin 9 bulgusu düzeltildi: bir sıçramadan sonra donan skor, antrenman sayılan kurulum setleri, koçta şişen fotoğraf maliyeti, hesap silme ve çıkışta kalan ayarlar. Ağırlığı olmayan sete dokunmak artık 0 kg yazmıyor, kiloyu soruyor.
- 587. dk CI'da 25 dakikayı aşan arayüz işi ikiye bölündü (test sayısı aynı). İlk kurulum baştan sona simülatörde yürünüp doğrulandı: gösterilen skor kaydedilen setle aynı, Geçmiş'te "Where you started".
- 587–615. dk Belgeler, App Review öz denetimi ve yayın sırası yazıldı (YAYIN-KONTROL P103–P104). iPhone Duo açık ekranı gerçek ölçüde
  yeniden gezildi, 7 düzeltme yapıldı.
- 615–644. dk Üçüncü bağımsız kod incelemesinin 6 bulgusu düzeltildi: geri yüklemede bozulan lb ağırlıkları ve sahte rekorlar, çıkış–girişte
  silinen haftalık plan, ilk gün kaybolan elle eklenen set, dokunulmadan değişen kilo, ek sürede çevrimdışı kapanan Pro (DECISIONS C38–C41).
- 638–648. dk 43 ekranın iki dilde bağımsız görsel incelemesi: 10 bulgunun 8'i düzeltildi, 2'si kısmen (tek hafta tanımı, Kaydet düğmesi, su kartı,
  büyük yazı altındaki boşluk, Türkçe cümleler, geçen seferin altına inmeyen hedef; C42–C44). Kısmi kalanlar: ödeme sayfasında
  sekme çubuğu duruyor, seviye halkasının içinde yalnızca sayı var.
- 648–664. dk Dördüncü bağımsız inceleme (hız, yönlendirme, program düzenleyici, yemek girişi) 8 bulgu verdi; 7'si bütünüyle, 1'i kısmen düzeltildi: gram alanında
  kendiliğinden beliren "1", geri alınan günün kaybolan günü, pazar antrenmanının grafikten düşmesi, her dönüşte baştan okunan kayıtlar,
  antrenmanın arkasında açılan bağlantılar (C45–C48). Bağlantı simülatörde denendi.
  Ödül ve seri
  hesabı ana iş parçacığından alındı. Kısmi kalan: açık bir sayfa (sheet) varken gelen bağlantı hâlâ onun arkasında açılıyor; sayfayı
  kapatmak yazılanı sileceği için bilerek dokunulmadı.
- 668–683. dk Mağaza görüntüleri yeniden çekildi: İngilizce özet, sayaç başlamadan yakalanmıştı ("0 kg"). Tanıtım videolarının boş açılan ilk
  0,7 saniyesi kesildi. Gram alanı ve program adını geri alma simülatörde elle denendi; adın iki kez kaydedilmesi düzeltildi. Büyük
  yazıda iki satıra taşan düğme metni ortalandı.
- 683–720. dk Ödül hesabı ana iş parçacığından alındı. CI'da erişilebilirlik denetiminin bulduğu skorsuz profil kartı düzeltildi. Rapor
  yazıldı.
- 23 Aralık 2026, ayrı görev ([`GOREV-AKISLAR.md`](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/GOREV-AKISLAR.md)): bütün akışlar elden geçirildi, dal `claude/flows-rebuild`, taslak PR 139. Rapor:
  `docs/yayin/AKISLAR-RAPORU.md`.

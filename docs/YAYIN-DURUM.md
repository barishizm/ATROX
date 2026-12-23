# Yayın çalışması durumu

- Başlangıç: `1797982217` (2026-12-23 01:30 EET)
- Dal: `claude/release-mission` (origin/main c8a822d üzerinden)
- Higgsfield: başlangıç kredisi 74,83; üst sınır 37,4. Harcanan: 0
- "Önce" görüntüleri: `docs/yayin/once/` (43 ekran, iPhone 14, EN, koyu)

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
- [ ] R15 Güvenlik, senkron ve çökme taraması; taslak PR, CI yeşil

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
- 648–664. dk Dördüncü bağımsız inceleme (hız, yönlendirme, program düzenleyici, yemek girişi) 8 bulgu verdi, 8'i de düzeltildi: gram alanında
  kendiliğinden beliren "1", geri alınan günün kaybolan günü, pazar antrenmanının grafikten düşmesi, her dönüşte baştan okunan kayıtlar,
  antrenmanın arkasında açılan bağlantılar (C45–C48). Bağlantı simülatörde denendi; ötekiler testle ve kod okuyarak doğrulandı.

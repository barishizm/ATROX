# ATROX autopilot raporu

Başlangıç: 22 Aralık 2026 02:20. Dal: `autopilot` (push edilmedi). Son güncelleme: 22 Aralık 18:00. **Çalışma 24 saat dolmadan, senin isteğinle bitirildi.** 04:10 ile 08:16 ve 14:55 ile 17:11 arasında çalışılmadı.

## Kısa özet

Uygulama zaten olgundu; bu çalışma onu baştan kurmuyor, zayıf yerlerini bulup düzeltiyor. İlk saatte üç veri kaybı/erişim
sorunu, set kaydının akışı, hareket araması ve yanlış bir "takıldın" uyarısı düzeltildi. Hesapsız kullanım ve Strong/Hevy'den
geçmiş aktarma eklendi. Kilit ekranından set bitirme, açık görünüm, büyük yazı ve
paketli yiyecek araması sonradan eklendi ya da onarıldı.

**Düzeltme:** 8. maddeye (hesapsız kullanım) ilk raporda "bitti" yazmıştım, yanlıştı. Düğme yalnızca testlerin açtığı bir
sayfadaydı; gerçek "Başla" yolundaki kayıt sayfasında yoktu. 22 Aralık 11:05'te düzeltildi ve gerçek yolu izleyen bir test eklendi.

**Bilmen gereken bir olay:** İlk test koşum, simülatördeki geliştirici hesabının 50 antrenmanını sildi. Sebep uygulamadaki
gerçek bir hataydı (aşağıda 1. madde). Verinin tamamını veritabanı günlüğünden geri yükledim ve kontrol ettim: 50 antrenman,
574 set. Yedek: `~/Downloads/ATROX-simulator-backup-2026-12-22`.

## Biten işler

| # | İş | Kullanıcı için ne değişti | Nasıl doğrulandı |
|---|---|---|---|
| 1 | Veri kaybı hatası | Cihazda başka hesaptan tek bir satır kalmışsa, giriş yapan kişinin gönderilmemiş antrenmanları dahil her şey siliniyordu. Artık yalnızca yabancı satırlar gidiyor. | Hatayı yakalayan testler; gerçek veride yaşandı |
| 2 | Depo açılamazsa | Uygulama sessizce boş bir hesap açıyordu. Artık "hiçbir şey silinmedi, tekrar dene" diyor. | Birim testleri. Ekranın kendisi simülatörde görülmedi |
| 3 | Zayıf bağlantıda açılış | Oturum bir saatte dolduğu için açılış internet cevabını bekliyordu. Artık hemen açılıyor. | Cevap vermeyen sunucu testi: 0,03 sn |
| 4 | Hareket arama | "bench" yazınca Bench Press geliyor (önce Bench Jump çıkıyordu); kas adıyla arama var; "Son kullanılanlar" gerçek geçmişten. | 15 kelimelik test + ekran görüntüsü |
| 5 | Set kaydı | Tuş takımındaki ✓ seti bitirip dinlenmeyi başlatıyor. Süpersette sıra eşe geçiyor, dinlenme tur sonunda. | Testler + ekran görüntüsü |
| 6 | Geri al | Silinen veya değiştirilen hareket ve set 6 saniye boyunca geri alınabiliyor. | Testler + ekran görüntüsü |
| 7 | Yanlış plato uyarısı | Ağır/hafif gün düzeninde ilerleyen kişiye "takıldın" denmiyor. | Testler + ekran görüntüsü |
| 8 | Hesapsız kullanım | Kayıt ekranında "Hesapsız devam et" var (yukarıdaki düzeltmeye bak). Sonradan hesap açınca her şey hesaba taşınıyor. Apple'ın 5.1.1(v) kuralı bunu istiyor. | Yarım kalan giriş dahil 6 senaryo testi + ekran görüntüsü |
| 9 | İkinci anket kalktı | Kayıttan sonra tam ekran beslenme anketi açılmıyor; "Günlük hedef belirle"ye basınca geliyor. | Test + ekran görüntüsü |
| 10 | Düz arama ve sayfalar | Arama alanı listenin üstünde yüzmüyor; küçültülmüş antrenman çubuğu dinlenme süresini ve sıradaki hareketi gösteriyor; 31,25 kg artık 31,2 görünmüyor. | Ekran görüntüsü |
| 11 | Strong ve Hevy'den aktarma | Dosyayı seç (ya da paylaş menüsünden ATROX'a gönder), emin olunmayan hareketlere bak, ekle. Rekorlar, Güç Skoru ve skorun geçmişi hepsinden hesaplanıyor. İkinci kez eklemiyor, tek dokunuşla geri alınıyor. | 26 test + ekran görüntüsü. Gerçek bir Strong/Hevy dosyasıyla denenmedi; biçimler yayımlanmış örneklerden |
| 12 | Antrenmanları dışa aktarma | Ayarlar'da CSV; diğer uygulamalar ve ATROX'un kendisi okuyabiliyor. | Gidiş-dönüş testi |
| 13 | Seviyeler kilo olarak | Hareket skoru sayfasındaki okunmayan grafik yerine her seviyenin kaç kilo istediği ve senin yerin. | Test. Simülatörde henüz görülmedi |
| 14 | Değerlendirme isteği ve abonelik satırı | İyi geçen bir antrenmandan sonra (en az 8 antrenman) App Store puanı istenir; Ayarlar'da abonelik satırı var. | Kural testli; ikisi de simülatörde görülmedi |

| 15 | Kilit ekranından set bitirme | Kilit ekranında sıradaki setin kilosu ve tekrarı yazıyor; "Set tamam" telefonu açmadan seti kaydedip dinlenmeyi başlatıyor. | Simülatörde basılarak denendi + testler |
| 16 | Ağırlığın neyi saydığı | Leg press, hack squat ve calf press skorda **tek taraf** olarak sayılıyor ama uygulama bunu yazmıyordu; iki tarafın toplamını giren kişinin skoru yaklaşık iki kat yüksek çıkıyordu. Artık sütunda "KG/TARAF" (dumbbell'da "KG/EL") yazıyor, içe aktarma da soruyor. | Testler. İçe aktarma sorusu simülatörde görüldü |
| 17 | İkinci incelemenin bulduğu 13 hata | Hesapsız kaydedilen gelişim fotoğrafları artık hesaba geliyor; kullanımdaki bir hesaba sormadan hiçbir şey karışmıyor; başka saat diliminde aynı dosya ikinci kez eklenmiyor; içe aktarma eski skorları bugünkü kiloyla yeniden yazmıyor. | Her biri için test |
| 18 | Açık görünüm | "Açık" veya "Sistem" seçilince sayfaların çoğu siyah kalıyor, başlıklar ve durum çubuğu okunmuyordu. Artık her sayfa gerçekten açık; koyu görünüm aynı kaldı. | 5 sekmenin resimleri |
| 19 | Büyük yazı | Koçun onay metni düğmelerin altında kalıyor, takvimde "12" iki satıra bölünüyordu. Set satırı büyük yazıda iki satırlık okunur bir düzene geçti. | Erişilebilirlik boyutu XL ile resimler + testler |
| 20 | Hareket başına dinlenme | Canlı antrenmanda hareketin menüsünden süre seçiliyor; program ya da hesap hatırlıyor. | Testler + ekran görüntüsü |
| 21 | Koç kartları | Program değişikliği önerileri hareketin adı yerine `barbell-bench-press-…` gibi kimlik gösteriyordu; yeni program kartı artık her günün hareketlerini yazıyor. | Test + ekran görüntüsü |
| 22 | Türkçe ve küçük ekran | Sürelerdeki "h / min", "1RM" ve "+10 %" yazımları dile göre; iPhone SE'de kesilen bildirim açıklaması düzeldi; haftalık özet boş hafta yerine son antrenmanlı haftayla açılıyor. | iPhone SE'de Türkçe tur |
| 23 | İlk antrenman | İlk açılış sorularından sonra Antrenman sekmesi, verilen cevaplara uyan programı doğrudan öneriyor (önce boş bir "Oluştur" düğmesi vardı). | İlk açılışın tamamı simülatörde gezildi |
| 24 | Sıradaki gün | Haftalık plan yoksa "Bir gün seç" listesi yerine sırası gelen gün, hedefleriyle birlikte geliyor; diğer günler altında. Widget ve kısayollar da dinlenme gününde bir sonraki planlı günü gösteriyor. | Testler + ekran görüntüsü |
| 25 | Widget'lar | Skor widget'ı uygulamadaki 100 noktayı ve seviyeyi, antrenman widget'ı hareketleri gösteriyor. | Simülatörün ana ekranında bakıldı |
| 26 | Sessiz kalan dinlenme bildirimi | Antrenman küçültülmüşken veya set kilit ekranından bitirilince "dinlenme bitti" bildirimi hiç gelmiyordu. Artık geliyor ve sıradaki seti söylüyor. | Testler. **Gerçek cihazda dene** |
| 27 | Canlı antrenmanda sıra ve süperset | Hareketin menüsünden yukarı/aşağı taşınıyor, alttakiyle süperset yapılıyor ya da süpersetten çıkarılıyor. | Testler + ekran görüntüsü |

| 28 | Paketli ürün araması | Kalori sekmesinde ürün araması **hiç çalışmıyordu**: Open Food Facts eski adresi kapatmış (503) ve uygulama bunu "sonuç yok" gibi gösteriyordu. Yeni adrese geçti; Türkçe aramalar da sonuç veriyor. Arama başarısızsa veya sonuç yoksa artık yazıyor ve elle girişi öneriyor. | Canlı sunucuda denendi, testler, ekran görüntüsü |
| 29 | Daha önce yediklerin | Öğüne yiyecek eklerken kendi kaydettiklerin en üstte; tek dokunuşla tekrar ekleniyor. Önce o öğünde yediklerin geliyor. | Testler + yeni UI testi |
| 30 | Pro sayfaları | Fotoğrafla kayıt tanıtımında sahte tabak ve boş övgü yerine gerçek bir yemek ve ne yaptığını anlatan metin var. Ödeme sayfasında **Kapat düğmesi yoktu**, eklendi; abone olunca geldiğin yere dönüyor. | UI testi + ekran görüntüsü |
| 31 | Hareketi Azalt | Onlarca animasyon bu ayarı dinlemiyordu. Artık hepsi dinliyor; kural kod denetimine eklendi. | Kod denetimi. Ayar açıkken gözle bakılmadı |
| 32 | Uygulama kapalıyken kilit ekranı | "Set tamam" uygulama tamamen kapatılmışken de çalışıyor ve kilit ekranı yenileniyor. | Simülatörde uygulama öldürülerek denendi |
| 33 | Vücut ağırlığı hareketleri | Ek ağırlıksız barfiks ve şınavda grafik düz sıfır, özet "0 kg" gösteriyordu. Artık en iyi set ve toplam tekrar gösteriliyor. "pull up", "pull-up", "pullup" aynı hareketi ilk sırada buluyor. | Testler + ekran görüntüsü |
| 34 | Sekmeler tek seferde açılıyor | Antrenman sekmesi önce "Bir gün seç", Analiz önce gri figür, Profil önce sıfırlar gösterip bir an sonra doğrusuna geçiyordu. Artık doğru içerik tek parça geliyor. | Ekran kaydı kare kare incelendi |
| 35 | "Verilerin geri yükleniyor" sayfası | Zayıf bağlantıda her yeniden denemede **uygulamanın tamamını kapatıyordu**; o sırada set kaydedilemiyordu. Artık yalnızca indirilecek veri varken çıkıyor ve "Bu sırada uygulamayı kullan" ile geçiliyor. | Test + ekran kaydı. Gerçek zayıf bağlantıda denenmedi |
| 36 | Kazara kapanan formlar | Elle yiyecek, yemek analizi ve özel hareket sayfaları aşağı kaydırınca yazdıklarını siliyordu; koçta silinemeyen sohbet silinmiş gibi görünüyordu. | Koç için test; formlar için yalnızca derlendi |
| 37 | "Bitir" ile özet arası | "Bitir"e basınca bir an "İlk hareketini ekle" boş ekranı görünüyordu. Artık bitirdiğin setler özet gelene kadar ekranda; özet tek parça geliyor. | Test + ekran kaydı |
| 38 | Dördüncü incelemenin 15 bulgusu | En önemlileri: "İ" ile başlayan ürün araması boş dönüyordu; barfikste "en iyi set" son antrenmanın ilk setini gösteriyordu; **başka bir gün açıkken elle girilen veya aranan yiyecek bugüne yazılıyordu**; Analiz bazen puansız gri kalıyordu. Hepsi düzeltildi. | Dördü için test; kalanlar okunarak ve mevcut testlerle |
| 39 | Günlük | Gece yarısı geçince günlük ve seri kendiliğinden yeni güne geçiyor. Oruç bitirmeden önce soruluyor. Su, seçtiğin birimle (ml / fl oz) yazılıyor. Yiyecek düzenleme sayfasından silinebiliyor; çift dokunuş iki kayıt yapmıyor. | Testler |
| 40 | İnternetsiz durum | Koç, profil, sıralama ve ödeme sayfasında yüklenemeyen bölüm artık bunu söylüyor ve "Tekrar dene" sunuyor. Onay sayfaları cevap vermeyen sunucuda 10 saniyeden fazla beklemiyor. | Testler. Gerçek zayıf bağlantıda denenmedi |
| 41 | VoiceOver | Eksik etiket ve değerler eklendi; koçun cevabı hazır olunca sesli duyuruluyor. | Otomatik denetim. **Elle dinlenmedi** |
| 42 | Kaloriler sekmesi | Bilinmeyen barkod hata yerine "ürün yok" diyor. Tarif seçili güne yazılıyor. Günlük hedef anketteki hareketliliğini kullanıyor, sayfada değiştirilebiliyor. Virgüllü sayı girişi doğru. Kamera izni kapalıysa barkod sayfası bunu söylüyor. | Testler; tarif ve kamera için yalnızca kod okundu |
| 43 | Antrenman ve geçmiş | **0 kg × 0 set artık kaydedilmiyor**; ✓ tuş takımını açıyor. Birim veya dil antrenman sırasında değişince ekrana yansıyor. Açık unutulan antrenman uygulamaya dönünce de soruluyor. Geçmişten hareket ve fotoğraflı ölçü silmeden önce soruluyor. Widget'taki "bugün yapıldı" gece yarısı kalkıyor. | Testler |
| 44 | Uygulama dili | Telefonun dili ile uygulamada seçilen dil farklıysa 50'den fazla yazı **telefonun dilinde** çıkıyordu (grafik başlıkları, gün kartları, tartı özetleri). | İki dilde test |

Önerdiğin [Appllama skill](https://github.com/Appllama/appllama-skills)'inin tasarım ölçütleriyle uygulama denetlendi (28 ile 31
ve 34 ile 36 arası oradan çıktı). Kod örnekleri React Native için; ölçütler SwiftUI'ye uygulandı. Araştırma yarısı Appllama Pro üyeliği
istediği için kullanılmadı. Skill alt sekmelerde yazı istiyor; yalnız ikonlu sekme çubuğu senin kararın olduğu için değişmedi.
Önerdiğin 14 animasyon kütüphanesinden iOS'a uyan tek kütüphane Lottie; onun için maskotun Lottie dosyaları gerekiyor.

UI testlerinde kalan beş hata kapandı: üçü benim eklediğim bir hataydı (koç onay düğmeleri bulunamıyordu), biri eskimiş bir
testti, biri de koçun "Uygulandı" çubuğundaki küçük düğmelerdi. Erişilebilirlik denetimi siyah üstüne beyaz yazıyı da "kontrast
hatası" sayabildiği için artık her uyarıyı ekrandaki piksellerden ölçüyor; sınır yine 4,5:1.

Bağımsız bir inceleyici ilk yedi işi okudu ve 10 hata buldu (ikisi benim eklediğim). Dokuzu testleriyle düzeltildi; biri
(eski ortak favori listesinin hangi hesaba ait olduğu bilinemiyor) yalnızca eski TestFlight kullanıcılarını etkiliyor.

## Alanların durumu

| Alan | Durum | Not |
|---|---|---|
| Arayüz | Büyük ölçüde | Koyu, açık, iPhone SE, büyük yazı ve iPhone 18 Pro Max turları yapıldı. Geri düğmesinde sistemin camı kalıyor |
| Hareket ve titreşim | Kısmen | Mevcut; Hareketi Azalt her yerde dinleniyor. Cihazda bakılacaklar aşağıda |
| Sunucu | Var | Supabase; bu çalışmada uzak sunucuya hiçbir şey yazılmadı |
| Abonelik | Var | StoreKit 2 ve yerel yapılandırma çalışıyor; ödeme ekranı Apple'ın istediklerini gösteriyor |
| Erişilebilirlik | Kısmen | Otomatik denetim testleri var; elle VoiceOver turu yapılmadı |
| Diller | Var | Türkçe ve İngilizce, eksik metin yok; tekil/çoğul ve yüzde yazımları düzeldi |
| Performans | Kısmen | 450 antrenmanlık geçmişte bir seti tamamlamak 3 ms (Mac'te, Debug). Gerçek cihazda ölçülmedi |
| Gizlilik bildirimi | Var | Denetim betiği geçiyor |
| App Store metni ve gizlilik politikası | Kısmen | Mağaza metni `docs/APP-STORE-LISTING.md`; gizlilik politikası taslağı düzeltildi, yayınlanmadı |

## Sayılar

Derleme başarılı. Testler: uygulama 566, DataKit 622, StrengthKit 96, DesignSystem 42, CoachKit 85; hepsi geçiyor. Lint temiz.
Son tam UI koşusunda 35 test geçti, 2 test düştü: ikisi de boş bir sete ✓ basıyordu, bu artık bilerek engelleniyor. Testler
sayı girecek şekilde güncellendi ve geçti. Ekran turları normal koşuda atlanır.

App Store iade testi (`refundRevokesAccess`) iki kez düştü; satın alma kodu değişmemişti, simülatör yeniden başlatılınca dört koşuda da geçti.

## Yapılmayanlar

- 39 ile 44 arasını bağımsız bir inceleyici okumadı.
- Yeni sayfaların çoğuna gözle bakılmadı: hedefteki hareketlilik seçimi, geçmişten silme onayı, unutulan antrenman sorusu, barkodda kamera izni. Canlı antrenman, Kaloriler ve Antrenman sekmesi Türkçe ve koyu görünümde görüldü.
- Açık görünümde ve iPhone SE'de ekran kaydı, elle VoiceOver turu, gerçek cihaz ve gerçek zayıf bağlantı denemesi.
- Yaz/kış saati geçişinde hafta ve seri, Apple Health aktarması, senkron çakışmaları ve kısayollar denetlenmedi.

## Gerçek cihazda bakman gerekenler

- Tuş takımında ✓ basınca titreşim ve dinlenme çubuğunun gelişi.
- Süpersette sıradaki sete kayma ve "geri al" çubuğu.
- Kilit ekranında "Set tamam": telefon kilitliyken seti kaydetmeli, süpersette eşin adını göstermeli.

## Senden beklenenler

**Hacim nasıl sayılsın?** Dumbbell'da tek elin kilosu sayılıyor, barfikste vücut ağırlığı hiç sayılmıyor. Fitbod iki eli, Hevy
barfikste vücut ağırlığını sayıyor. Sunucu (koç ve arkadaş profili) aynı kuralı kullandığı için tek başıma değiştirmedim (X9).

**Leg press, hack squat ve calf press kayıtlarına bak:** iki tarafın toplamını girdiysen skorun olduğundan yüksek. Eski kayıtlara
dokunmadım, çünkü hangisini girdiğini bilemem.

Elinde gerçek bir Strong veya Hevy dışa aktarma dosyası varsa Ayarlar › Antrenmanları içe aktar ile dene.

`docs/BLOCKED.md`: **yayındaki gizlilik politikası kamera ve mikrofon kullanılmadığını söylüyor, bu yanlış**; staging sunucusu katalog isteğine 404 dönüyor; koç onay ekranında DeepSeek adının ilk ekranda geçip geçmeyeceği.

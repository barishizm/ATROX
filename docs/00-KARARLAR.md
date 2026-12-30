# 00 — Kararlar ve Araştırma Bulguları

Son güncelleme: 2026-12-23. Bu dosya projenin "anayasası"dır; buradaki bir kararı değiştirmek tüm prompt listesini etkiler.

## 1. Ürün tanımı

**Tek cümle:** Antrenmanını kaydet, her hareketteki gücünün kendi kategorindeki insanlara göre 100 üzerinden kaç olduğunu
öğren, verini bilen bir yapay zekâ koçla geliş.

**Farklılaştırıcılar**

1. **Güç Skoru:** Kendi eğittiğimiz, cinsiyet/yaş/vücut ağırlığına koşullu, kalibre edilmiş yüzdelik modeli. Skorun
   yanında her zaman *kime göre* ve *ne kadar emin olduğumuz* gösterilir.
2. **Kas grubu ısı haritası ve dengesizlik analizi:** "Çekiş gücün itişine göre geride" gibi somut içgörüler.
3. **Ajan koç:** Sohbet etmekle kalmaz; geçmişi sorgular, program önerir, kullanıcı onayıyla uygulamaya yazar.
4. **Hızlı set girişi:** Salonda tek elle, üç dokunuşta set kaydı; dinlenme sayacı kilit ekranında.

## 2. Kullanıcıyla kesinleştirilen kararlar

| # | Konu | Karar |
|---|---|---|
| 1 | Geliştirme ortamı | Mac'te yerel Claude Code; derleme/simülatör/test döngüsü yerelde |
| 2 | Teknoloji | Native SwiftUI (Swift 6, SwiftData) |
| 3 | Backend | Supabase |
| 4 | Minimum iOS | iOS 26+ |
| 5 | Kapsam | Tam antrenman takipçisi + analiz |
| 6 | Skor referansı | Varsayılan: düzenli salon kullanıcıları. Seçilebilir: genel nüfus, yarışmacı sporcular |
| 7 | Skor seviyeleri | Hareket + kas grubu + genel skor + gelişim hızı + dengesizlik |
| 8 | Çıkarım | Cihaz üstünde; model paketi buluttan güncellenir |
| 9 | LLM | DeepSeek V4.1 Flash, yalnızca resmi DeepSeek API (`deepseek-flash`). OpenRouter kullanılmaz (kullanıcı kararı, 2026-11-14) |
| 10 | Koç yetkisi | Ajan: veriyi okur, değişiklik **önerir**, kullanıcı onayıyla uygulanır |
| 11 | Görseller | free-exercise-db fotoğrafları + kendi kas haritamız |
| 12 | Diller | Türkçe + İngilizce |
| 13 | Gelir | Freemium abonelik (StoreKit 2) |
| 14 | Giriş | Apple + Google + e-posta |
| 15 | Health/Watch | HealthKit + Live Activity v1.0'da; Watch uygulaması v1.x |
| 16 | Tasarım | Koyu, atletik, veri odaklı, modern-minimal. Üç marka rengi (2026-12-08, kullanıcı kararı; 2026-11-14 tarihli `#21232E`/`#105BFF`/`#FE8500` setinin yerine): `#16181D` mürekkep (açık modda metin, dolgu üstü koyu yazı), `#3A6BE0` ana vurgu (mavi), `#F0904A` ikincil vurgu (kayısı: seri, rekor, oruç). Tüm tonlar aynı "mat ama canlı" doygunlukta seçildi. Koyu zeminde mavi metin/ikon için AA'yı geçen açık ton `#8CADFA` kullanılır. Koyu modda zemin siyah, yüzeyler nötr grafit (`#1E2026`/`#282A31`). Değerler `Palette.swift`te, AA testleri `PaletteTests`te. **Renkleri 16k değiştirdi.** |
| 16a | Tasarım (Kalori ekranı) | Kalori sekmesinin Diary blokları kendi renklerini taşır (2026-12-03, 2026-12-08 güncellendi): Kalori yaprak yeşili (`DSColor.nutritionGreen`, `#7AD08A`), Su gök mavisi (`DSColor.nutritionWater`, `#5BB8F0`, derinliğe `nutritionWaterDeep` ile iner; turkuaz yosunlu göründüğü için bırakıldı), Oruç marka kayısısı (`DSColor.highlight`). Makrolar sekme genelinde tek skalada: protein mavi, karbonhidrat amber, yağ gül. Diary/Recipes seçicisi nötr. Üç marka rengi kuralına yalnızca bu sekme için istisnadır. **Renk değerlerini 16k değiştirdi.** |
| 16b | Tasarım (yüzeyler) | Liquid Glass temasından çıkıldı (2026-12-14, kullanıcı kararı): uygulama "modern ve minimal" çizgiye geçer. Yeni ekranlarda `glassEffect`/`.glass` buton stilleri kullanılmaz; yerine düz `surfaceRaised` yüzey + ince `separator` çizgisi ve standart `bordered`/`borderedProminent` butonlar. Araç çubuğu butonları ayrı durur, ortak cam kapsül gizlenir (`sharedBackgroundVisibility(.hidden)`). İlk uygulandığı yer Koç ekranı; diğer ekranlar kademeli taşınır. **Cam yasağını 16k kaldırdı.** |
| 16c | Tasarım (ilerleme grafiği) | Analiz'deki Tahmini 1RM grafiği Apple Health'in ağırlık grafiğinin yapısını ve rengini birebir alır (2026-12-21, kullanıcı kararı): Health moru (`DSColor.chartLine`, `#C843E9`) çizgi ve içi boş halka noktalar, kesikli dikey ızgara, sağda dört kademeli eksen; aralıklar H/A/3A/6A/Y (gün, gün, haftalık ortalama, haftalık ortalama, aylık ortalama). Rekorlar ayrı renkle işaretlenmez (2026-12-21). Üç marka rengi kuralına yalnızca bu grafik için istisnadır. **Çizgi rengini 16k değiştirdi.** |
| 16d | Tasarım (uygulama yenilemesi) | 2026-12-22, kullanıcı "baştan sona yenile" dedi, ayrıntılar tasarımcı kararı ([spec](superpowers/specs/2026-12-22-app-redesign-design.md)): 16b tamamlandı, cam ve arka plan parıltısı uygulama genelinde kalktı (yalnızca fotoğraf/çizim üstündeki karşılama ve ilk kurulum ekranlarında cam kalır; 16a renkleri aynen, Kalori'nin zemin parıltısı kalktı). ~~Başlık ve rakamlar SF Pro sıkışık (condensed).~~ (16j değiştirdi.) Güç Skoru halka yerine 100 nokta = 100 kişi (`PopulationField`). Program günü sayfasında Set Ekle akışı aynı kalır, altına ikinci eylem olarak "Canlı antrenman başlat" gelir. Haftalık seri alevsiz yazılır ("12 hf"); alev yalnızca günlük seridir. **Cam yasağını 16k kaldırdı.** |
| 16e | Tasarım (yeni görünüm) | 2026-12-22, kullanıcı "istiyorsan sıfırdan yap, yeter ki güzel bir şey çıksın" dedi: 16b ve 16d'nin düz siyah, çizgili görünümü kalktı. Antrenman günleri fotoğrafla açılır (kaslara göre seçilir), kartlar üstten ışık alan koyu gri yüzeydir, ana düğme mavi ve ışıklıdır (16k ile değişti: beyaz, ışıksız), alt menü yüzen bir kapsüldür ve seçili sekmenin adını gösterir. Bugün sayfasında Güç Skoru yeniden kadranla gösterilir; 100 noktalı gösterim hareket skoru sayfasında kalır. Fotoğraflar Higgsfield ile üretildi. Ayrıntı: [DESIGN.md](DESIGN.md), DECISIONS B11–B16. |
| 16f | Tasarım (yayın çalışması) | 2026-12-23, kullanıcı ürün ve tasarım kararlarını yayın çalışmasına bıraktı ([`GOREV-YAYIN.md`](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/GOREV-YAYIN.md)): kurulum ilk Güç Skoru ile biter (tek set, atlanabilir) ve Pro bir kez önerilir; uygulama Antrenman'da ya da en son bırakılan sekmede açılır (sekme sırası aynı); maskot hareketlidir; hareket hedefi, ay/yıl özeti, dört stilli paylaşım kartı ve yeni widget'lar eklendi; iPhone Duo'nun açık ekranında menü yanda, sayfalar iki sütun. Hareket adları Türkçe uygulamada da İngilizcedir (P026 kararı); arama Türkçe adları da bulur. Gerekçeler: DECISIONS C1–C37. |
| 16g | Tasarım (alt menü) | 2026-12-23, kullanıcı kararı: 16e'nin yüzen kapsül alt menüsü kalktı, önceki düz menü geri geldi: kart, çizgi ve gölge yok, yalnızca ikonlar doğrudan zeminde durur, seçili ikonun arkasında hafif bir kare olur. Geniş ekrandaki yan menü (16f) değişmedi. |
| 16h | Tasarım (butonlar) | 2026-12-23, kullanıcı kararı: butonlar artık kapsül değil, yumuşak köşeli dikdörtgendir. Köşe yarıçapı yüksekliğin dörtte biridir, en fazla 14 pt; tek kaynak `DSButtonShape`. Seçim çipleri ve sekmeli seçiciler de aynı şekli kullanır. İlerleme çubukları ve rozetler kapsül, yalnızca ikonlu düğmeler yuvarlak kalır. |
| 16i | Ürün (akışlar) | 2026-12-23, kullanıcı akış kararlarını devretti ([`GOREV-AKISLAR.md`](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/GOREV-AKISLAR.md)): kurulum hesapsız başlar, on sorudan bir haftalık program çıkar, hesap en sonda önerilir. Kalori hedefi profilden, tartıdan ve antrenmandan hesaplanır, değişince nedenini yazar; haftalık değerlendirme yalnızca onayla düzeltir. Uygulama içi kamera fotoğraf ve barkod için tektir. Antrenman hatırlatması kapalı gelir. Ayrıntı: DECISIONS D1–D34, `BESLENME-BILIMI.md`, `yayin/akislar.md`. |
| 16j | Tasarım (yazı ve metin) | 2026-12-24, kullanıcı isteği ("yazılar büyük, çok ve uzun; web sitesine yapılmış gibi"), ayrıntılar tasarımcı kararı: 16d'nin sıkışık (condensed) ve ağır başlıkları kalktı. Tek aile, normal genişlikte SF Pro; başlık en çok 28 pt, kalınlık en çok bold, büyük harfli küçük etiket yok. Her yazı `DSFont`/`DSHero` belirtecinden gelir (SwiftLint `free_font`). Başlık açıksa altına açıklama yazılmaz; rıza, hukuk, fiyat, sağlık ve silme metinleri kısaltma kapsamı dışındadır. Gerekçe ve karşılaştırma: [DESIGN.md](DESIGN.md), DECISIONS D44–D46, `yayin/yazi/`. |
| 16k | Tasarım (renk ve cam) | 2026-12-26, kullanıcı kararı. **Renk:** mavi ve kayısı "yapay zekâ yapımı" bulundu, ardından denenen çam yeşili de reddedildi ("direkt beyaz yap, sade canlı bir beyaz"). Ana eylem koyu zeminde beyaz, açık zeminde mürekkep siyahıdır (`#111111`; beyaz zeminde beyaz düğme görünmez). Griler renksizdir. Renk yalnızca bilgi taşır: kazanılan (seri, rekor) pirinç, skor seviyeleri, makrolar, su, uyarı ve hata. 16'daki üç marka rengi ile 16a ve 16c'nin renk değerlerinin yerine geçer. **Cam:** 16b ve 16d'deki cam yasağı kalktı. Dokunulan düğmeler Liquid Glass'tır; ana eylem dolu (`.glassProminent`), diğerleri renksiz camdır ("glass efektin arkasına hiç renk koyma"). Kart, liste satırı ve sayfa zemini cam olmaz; alt menü (16g) ve geniş ekrandaki yan menü değişmedi. Değerler `Palette.swift`te, üreten betik `yayin/ui/palet.py`. Gerekçe: DECISIONS D50–D64, [DESIGN.md](DESIGN.md). |
| 16l | Tasarım (Kalori başlığı, seri ve XP) | 2026-12-28, kullanıcı kararı. Kalori başlığında menü ve takvim düğmesi yok: tarihe dokununca takvim açılır, tarihin ilk harfi alttaki seçili sekmenin kenarıyla aynı hizada başlar. Günlük serinin alevi pirinç değil gerçek alev renklerindedir (kırmızı uç, turuncu gövde, sarı çekirdek; `flame*`); rekor ve hedefler pirinç kalır. Serinin yanında XP durur: mavi şimşek (`xp`, `xpFill`), çevresinde sonraki kademeye dolan halka, toplam XP. Mavi yalnızca XP ve kademe içindir, düğme rengi olmaz. XP kuralları değişmedi (`XPRules`); rozet görünürken sıradan XP bildirimi açılmaz, XP rozete uçar. Menüdekiler taşındı: yapay zekâ ile yemek paylaşımı Ayarlar › Veri kullanımı, kaynaklar Ayarlar › Hakkında, mutfak tercihleri Tarifler'in filtre satırı. 16k'nın seri rengini değiştirir. |
| 16m | Ürün (seri dondurma) | 2026-12-28, kullanıcı kararı. Boş geçen gün günlük seriyi hemen bitirmez: her takvim ayında 4 dondurma hakkı vardır ve kendiliğinden harcanır. Donan gün seriye eklenmez; sonraki kayıtta seri kaldığı yerden devam eder. Aynı ayda beşinci boş gün seriyi bozar, haklar sonraki aya devretmez. Donmuşken alev buz mavisidir (`ice*`), kayıt yapılınca yeniden yanar. Hak kayıt geçmişinden hesaplanır, ayrıca saklanmaz (`StreakHistory`); XP sayfasının her etkinliği sayan serisi kendi haklarını ayrı sayar, ama yemek serisinin dondurduğu gün onu da tutar: hiçbir zaman yemek serisinden kısa görünmez. |
| 16n | Ürün (Kalori ilk kurulumu) | 2026-12-28, kullanıcı kararı. Kalori hedefi yoksa sekmeye girince tam ekran kurulum kendiliğinden açılır: Günlük, fotoğraf, sesle yazma, su ve Tarifler hareketli görsellerle tanıtılır, her izin kullanıldığı yerin sayfasında istenir (kamera; konuşma tanıma ve mikrofon; hava durumu için konum; Apple Sağlık), hesabı olana yemek paylaşımı onayı kendi sayfasında sorulur (metin aynı gün yarıya indirildi, anlamı değişmediği için sürüm `2026-11` kaldı; barkod satırı gizlilik politikasında), sonda hedef belirlenir. Kapatılabilir; hedef belirlenene kadar uygulama her açıldığında bir kez gelir ve kaldığı sayfadan sürer. Yeni telefonda önce ilk eşitleme beklenir. İzin isteyecek sayfada tek düğme "Devam"dır ve sistemin sorusuna götürür; ret akışı durdurmaz. Kalori sekmesi bildirim göndermediği için bildirim izni istenmez. Hedef yokken göstergenin solunda zeminsiz, yazısız bir hedef tahtası durur; aynı akışı açar. Hedef varken solda yalnızca yenilen kalori yazar; hedef, ortadaki göstergeye dokununca değiştirilir. Sağda her zaman "Yakılan" yazar; veri yokken sayının yerinde kalp durur, Sağlık bağlı değilse dokununca bağlanır. |
| 16o | Tasarım (Workout üstü) ve skor | 2026-12-29, kullanıcı kararı. Workout sayfasının tepesinde fotoğraf yerine Güç Skoru durur: yalnızca kadran ve sayı, kart zemini, başlık, paylaş düğmesi, açıklama ve "Analizini gör" yok (kullanıcı: "sadece kadran ve skor gözüksün yeter"). Skor geçiciyse ya da yoksa altında kısaca ne gerektiği yazar. Altında ortada yalnızca günün antrenmanının adı ya da "DİNLENME GÜNÜ", sonra hafta şeridi, sonra Başla (dinlenme gününde yerine iki düğme: "Antrenman seç" (programların günlerini listeler) ya da "Kardiyo yap"). Kadran program yokken de oradadır. Program kartlarının fotoğrafları kalır. 16e'nin "Antrenman günleri fotoğrafla açılır" cümlesini yalnızca bu sayfa için değiştirir. **Referans:** skorun ortası, yedi kaynağın (beş uygulama, Strength Level, laboratuvar ölçümleri) eşit oylu ortalamasıdır; D35'in "seviyeyi laboratuvar belirler" kuralının yerine geçer (D71). Ayrıntı: [spec](superpowers/specs/2026-12-29-strength-score-pool-and-dial-design.md). |
| 16p | Tasarım (RIR girişi) | 2026-12-29, kullanıcı kararı. Antrenman sırasında tekrara ya da RIR'a dokununca aynı klavye açılır; tuşların hemen üstünde çok koyu maviden griye giden RIR çubuğu (0'dan 4+'ya yarım adımlarla) ve altında kısa açıklaması durur. Menüden seçme kalktı. Yarım adım, "Set ekle"deki gibi `rir` (aşağı yuvarlanmış) + `rpe` (10 − RIR) olarak saklanır; sunucu şeması değişmez, skor tam sayıyı kullanır. |
| 16q | Tasarım (Antrenman üst çubuğu) | 2026-12-29, kullanıcı kararı. Haftalık seri kısaltılmadan yazılır ("13 hafta"; 16d'deki "12 hf" yerine), takvim simgesi günlük serinin alev kırmızısındadır (16l'deki pirinç yerine) ve arka plansızdır; Kalori başlığındaki seri ve XP ile aynı kalıp (16l): küçük simge, yanında değer, basınca hafif küçülme. Geçmiş ve "…" düğmeleri tek bir ortak cam zeminde yan yana durur, ayrı ayrı dokunulur. "…" menüsünde "Nasıl hesaplanıyor?" yoktur, yeri Ayarlar › Hakkında'dır. |
| 16r | Tasarım (koyu zemin) | 2026-12-30, kullanıcı kararı ("arka plan full siyah olsun"). Koyu modda sayfa zemini ve açılış ekranı tam siyahtır (`#000000`; önceki `#151515` yerine). Vücut figürü, maskot, hareket skoru ve dinlenme ekranının arkasındaki hafif beyaz ışık da kalktı. Kartlar, alt sayfalar ve açık mod değişmedi. |
| 16s | Tasarım (Profil geçmişi, Koç önerileri) | 2026-12-30, kullanıcı kararı. **Profil:** GitHub'ın commit geçmişi gibi, son bir yılın her günü bir noktadır (sütun hafta, satır gün): antrenman yapılan gün pirinç, öğün kaydedilen gün beyaz, ikisi birden olan gün yarı yarıya. Herkes yalnızca kendi günlerini kendi profilinde görür. Tüm zamanların toplamları (antrenman, süre, kaldırılan ağırlık) burada yoktur: denendi, bir yıl içinde anlamsızlaşacağı için kaldırıldı (2026-12-31). **Koç:** boş sohbetteki üç öneri ayrı ayrı, ince çerçeveli düğmelerdir; tek karta toplanması denendi, geri alındı. |
| 16t | Tasarım (ATROX Pro sayfası) | 2026-12-31, kullanıcı kararı ("daha da basitleştirelim, kaydırılacak kadar uzun olmasın, büyük bir 3B düğme koyalım, daha renkli ve canlı olsun"). **Sayfa kaymaz:** ad, dört madde, iki plan, tek düğme, fiyat satırı ve üç bağlantı bir ekrana sığar; yalnızca yazı boyutu ekrana sığmayacak kadar büyütülmüşse kayar. On satırlık karşılaştırma tablosu, deneme takvimi ve uzun yenileme metni kalktı (metin Kullanım Koşulları'nda). **Renk yalnızca arkadaki ışıktadır:** seviye renklerinin canlı tonları ağır ağır döner, Pro üyede pirinçtir. Kas figürü gridir, üstünden beyaz ışık geçer (renkli gövde denendi, beğenilmedi); dört simge alt menüdeki gibi çizgidir. **Düğme** gri metal bir tuştur (sarı denendi, beğenilmedi): basınca yuvasına iner, işlem bitene kadar aşağıda kalır ve araya onay koymadan doğrudan Apple'ın ödeme ekranını açar. Yıllık fiyatın altında aylık karşılığı yazar; çekilen tutar sayfanın en büyük yazısı kalır (App Review 3.1.2). Sayfa açık modda da koyudur. 16k'nın renk ve cam düğme, 16r'nin "figürün arkasında ışık yok" kuralına yalnızca bu sayfa için istisnadır. |
| 17 | Skorlanan türler | Ağırlıklı + vücut ağırlığı hareketleri; kardiyo yalnızca kaydedilir |
| 18 | Veri katkısı | İsteğe bağlı, anonim, güven veren dille (uygulama biçimi için §4'e bak) |
| 19 | Sosyal | Paylaşılabilir skor kartı + takip grafiği (2026-12-02, kullanıcı onayı: tek yönlü takip, arkadaşlığın yerini aldı; eski kabul edilmiş arkadaşlıklar karşılıklı takibe dönüşür). Hesap varsayılan **gizli** (takip isteği onay ister), "açık hesap" seçeneği var. Antrenman, program, rekor ve vücut ağırlığı her biri için kapalı / takipçiler / herkes düzeyinde paylaşılır (varsayılan kapalı). Sıralama takip edilenler arasında. |
| 20 | Ad | Ad `ATROX`; görünen ad tek yerden değişir |
| 21 | Lisans | PolyForm Noncommercial 1.0.0 (2026-12-27, kullanıcı kararı): ticari kullanım izinsiz yasak. `9e02e3e2` ve öncesi GPL-3.0 kalır. Katkı veren, proje sahibine ticari kullanım hakkı da verir (`CONTRIBUTING.md`) |

### 2.1 Pro kapsamı (P091) — kullanıcı onayına sunuldu

Antrenman kaydı asla ücretli olmaz. Pro, hesap açmadan da alınabilir; sonradan açılan hesap satın almayı üstlenir (5.1.1(v)). Kapılar tek yerde (`FeatureGate`, `ios/App/Sources/Purchases/FeatureGate.swift`) tutulur.

| Özellik | Ücretsiz | Pro |
|---|---|---|
| Antrenman kaydı, rutinler, geçmiş, rekorlar | Tam | Tam |
| Hareket skoru, kas grubu ve genel skor | Tam (salon referans grubu) | Tam |
| Temel grafikler (e1RM çizgisi, eğilim, hacim, sıklık, vücut ağırlığı, skor serisi) | Tam | Tam |
| AI koç | Günde 5 mesaj, düşünme kapalı | ~100 mesaj/gün, programlarda ve "Daha derin düşün" seçiliyken düşünme açık |
| Proaktif koç yorumları (antrenman sonrası, haftalık) | Yalnızca cihaz üstü antrenman yorumu | Sunucu yorumları |
| Gelişim tahmini ve plato analizi | Kilitli (çizgi ve eğilim açık) | Açık |
| İçgörü geçmişi | Son 14 gün | Tamamı |
| Referans grupları | Salon | Salon + genel nüfus + yarışmacı |
| Kas toparlanması | Hangi kas dinleniyor, figür ve günün notu | Ayrıca ne zaman hazır olduğu |
| Hareket hedefi | En çok 3 hedef ve ilerleme | Ayrıca tahmini tarih |
| Ay ve yıl özeti | Tam | Tam |
| Paylaşım kartları | Fotoğraf ve Gece stilleri | Ayrıca Kaslar ve Saydam |
| Yemek fotoğrafı analizi (kamera ve fotoğraf kitaplığı) | Kilitli (Pro tanıtım ekranı) | Açık |
| Yemek metin/ses analizi | Günlük kotalı | Daha yüksek kota |
| Hızlı ekleme (25 yaygın yiyecek), barkod, elle giriş | Tam | Tam |

Fiyat ve deneme süresi bu tabloda değil, App Store Connect'te (P092) ve `StoreKit/ATROX.storekit` içinde tutulur.

## 3. Benim verdiğim mühendislik kararları (gerekçeli)

| Konu | Karar | Gerekçe |
|---|---|---|
| Proje üretimi | XcodeGen | `.xcodeproj` birleştirme çakışması olmaz; Claude YAML düzenleyerek hedef ekleyebilir |
| Modülerlik | 4 yerel Swift paketi | Skor motoru UI'dan bağımsız test edilir; derleme süreleri kısalır |
| Yerel veri | SwiftData, çevrimdışı öncelikli | Salonda bağlantı zayıftır; kayıt asla ağa bağlı olmamalı |
| Senkronizasyon | Kendi "outbox" motorumuz | CloudKit yerine Supabase seçildi; kayıt bazında son-yazan-kazanır yeterli |
| Model çalışma zamanı | Core ML (`.mlpackage`) + saf Swift | Core AI iOS 27 ister; tabular modeller için Core ML geçerli yol. Hedefimiz iOS 26 |
| Model güncelleme | İmzalı model paketi (Ed25519) | İndirilen model dosyası kurcalanamaz; App Store güncellemesi gerekmez |
| Abonelik | Doğrudan StoreKit 2 + App Store Server Notifications V2 | Üçüncü taraf bağımlılığı yok; koç kotası sunucuda yetki bilmek zorunda |
| Analitik | TelemetryDeck + MetricKit | Kimlik toplamayan analitik; gizlilik etiketleri sade kalır |
| Yaş sınırı | 16+ | Sağlık benzeri veri + AI sohbeti; KVKK/GDPR rıza yaşı karmaşasından kaçınmak |
| Soyad | İsteğe bağlı | Veri minimizasyonu; analizde hiçbir işlevi yok |
| Push bildirimi | v1.0'da yalnızca yerel bildirim | APNs sunucu altyapısı v1.x'e ertelendi |

## 4. Düzeltilmesi gereken bir istek: "otomatik tikli" rıza kutusu

Veri katkısı için kutunun **işaretli gelmesini** istedin. Bunu aynen uygulamamayı öneriyorum, çünkü:

- GDPR'da önceden işaretlenmiş kutu geçerli rıza sayılmıyor (ABAD *Planet49* kararı); KVKK'da açık rıza da
  kullanıcının aktif bir eylemini gerektiriyor.
- App Store incelemesinde önceden işaretli rıza kutuları yanıltıcı kabul edilip ret sebebi olabiliyor.

**Aynı hedefe (yüksek katılım + güven) ulaşan tasarım:** Onboarding'de tek amaçlı bir ekran.
Başlık: "Modeli birlikte geliştirelim". Üç kısa güvence satırı (isim/e-posta gitmez · yalnızca yaş aralığı, kilo,
cinsiyet ve en iyi setler · istediğin an kapatırsın). Büyük birincil düğme **"Anonim olarak katkı sağla"**, altında
sade ikincil bağlantı "Şimdi değil". Kutu yok, dolayısıyla "ön işaret" sorunu da yok; birincil düğme varsayılan
yol olduğu için katılım oranı yüksek kalır. Hukuki metinler yayın öncesinde bir hukukçuya gösterilmelidir (P101).

## 5. Araştırma bulguları

### 5.1 LLM

- `deepseek-v4-flash` adı emekli; güncel model **DeepSeek-V4.1-Flash-1214** (2026-12-14, 1017'nin yerine; fiyat ve çağrı biçimi aynı, paralel araç çağrısı yapar), resmi API adı `deepseek-flash` (takma ad en yeni sürüme yönlenir, kod değişikliği gerekmez).
  1M bağlam, araç çağırma, JSON çıktısı, görsel girdi; düşünme modu varsayılan açık.
- Resmi fiyat (1M token): girdi $0.30 (yoğun) / $0.15 (sakin), önbellek isabeti $0.006 / $0.003, çıktı $1.20 / $0.60.
  Yoğun saat: hafta içi 01:00–04:00 ve 06:00–10:00 UTC.
- **2026-11-14 kararı:** OpenRouter kullanılmaz; koç yalnızca resmi DeepSeek API'yi kullanır (tek anahtar
  `DEEPSEEK_API_KEY`). Gerekçe: uzun ve sabit sistem istemiyle resmi API'nin önbellek indirimi; tek sağlayıcı = tek
  veri işleyen şirket (onay metni sade). Yedek sağlayıcı yok; ilk olaydan önceki 408/429/5xx/zaman aşımında aynı
  API'ye bir kez yeniden denenir. Proxy her isteğin maliyetini kaydeder (P073).

### 5.2 ML verisi

- **OpenPowerlifting:** ~3M+ yarışma kaydı; cinsiyet, yaş, vücut ağırlığı, ekipman, squat/bench/deadlift, "Tested"
  bayrağı. Proje verisini kamu malı olarak yayımlıyor (indirirken LICENSE dosyası teyit edilecek — P047).
  **Boy bilgisi yok.** Yarışmacıları temsil eder; salon ortalaması değildir.
- **van den Hoek ve ark. 2024** (809.986 kayıt): doğrulama için bağımsız referans. 18–35 yaş 90. yüzdelik:
  squat 2.83×/2.26× VA, bench 1.95×/1.35×, deadlift 3.25×/2.66× (erkek/kadın).
- **Çok kullanıcılı gerçek salon logunun ham hâli açık veri olarak yok**, ama bazı uygulamalar kullanıcılarının yüzdelik
  tablolarını yayımlıyor (GymStreak CC BY 4.0, Gravitus atıfla; `ml/data/GYM_APPS.md`). Salon kullanıcısı dağılımı ilk
  sürümde kalibrasyonla türetilir, sonra uygulamanın kendi verisiyle öğrenilir. Seviyeyi yedi kaynağın eşit oylu
  ortalaması belirler: beş uygulama, Strength Level ve laboratuvarda ölçülmüş 1RM'ler (D71; önceki kural D35).
- **Strength Level** seviye tanımları (5/20/50/80/95. yüzdelik) ve yayımlanmış tablolar kalibrasyon çapası olarak
  kullanılabilir; tablolar toplu kopyalanmaz, az sayıda çapa noktası kaynak gösterilerek elle derlenir.
- **Referans eğrisi yöntemi:** GAMLSS/LMS büyüme eğrilerinin ve el kavrama gücü normlarının standart yöntemi
  (Nevill, Tomkinson ve ark.). Bizim model yarışmasında (P050–P053) temel aday.
- **1RM tahmini:** Formüller 2–10 tekrarda güvenilir, 10+ tekrarda bozulur ve harekete göre değişir. İkincil
  kaynaklardaki hata yüzdeleri doğrulanmadı; P054'te birincil makalelerden teyit edilecek.

### 5.3 Platform

- iOS 27 ile **Core AI** geldi (PyTorch → `.aimodel`, iOS 27 şart). Core ML kaldırılmadı; ağaç ve tabular modeller
  için hâlâ önerilen yol. iOS 26 hedeflediğimiz için Core ML kullanıyoruz; Core AI'a geçiş v2 konusu.
- **Foundation Models** (Apple'ın cihaz üstü LLM'i) iOS 26'da mevcut; çevrimdışı kısa özetler için yedek (P083).
- **App Store 5.1.2(i):** Kişisel veri üçüncü taraf AI'a gönderilmeden **önce** kime ne gittiğini söyleyen açık
  onay ekranı zorunlu. İstek onaydan önce atılırsa ret sebebi.
- **XcodeBuildMCP** Claude Code'a derleme/simülatör/test araçları verir (P001'de kurulur).

### 5.4 İçerik

- **free-exercise-db:** 800+ hareket, Unlicense (kamu malı). Alanlar: `force`, `level`, `mechanic`, `equipment`,
  `primaryMuscles`, `secondaryMuscles`, `instructions`, `category`, `images` (hareket başına genelde 2 JPG).
  17 kas: abdominals, abductors, adductors, biceps, calves, chest, forearms, glutes, hamstrings, lats, lower back,
  middle back, neck, quadriceps, shoulders, traps, triceps.
- **Kas haritası:** `react-native-body-highlighter` (MIT) SVG yolları SwiftUI `Shape`'e çevrilebilir; LICENSE dosyası
  P029'da teyit edilecek ve atıf eklenecek.
- **Analiz › Kaslar figürü (2026-12-15, kullanıcı kararı):** Analiz sekmesinin Kaslar bölümünde SVG harita yerine
  BodyParts3D 3.0'dan (DBCLS, **CC BY 4.0**, yalnızca atıf) render edilmiş, hafif açılı (20°) sabit ön/arka anatomik
  figür kullanılır: nötr taban görsel + kas grubu başına maske + dokunma haritası (`DesignSystem/AnatomyFigure`,
  `AnatomyFigureView`). Diğer ekranlardaki küçük haritalar SVG olarak kalır. **Z-Anatomy kullanılmaz:** CC BY-SA 4.0
  ve bakımcısı modeli kullanan uygulamanın tüm kodunun açılmasını istiyor (Z-Anatomy/Models-of-human-anatomy #6, #13,
  #14). Atıf Hakkında › Açık kaynak lisansları ekranında. Görselleri üreten hat: `tools/anatomy/`.
  Figür tam genişlikte durur; Güç görünümünde her skorlu kas kendi seviye rengini (`DSColor.level`) alır, altında
  "Puansız" + altı seviyelik renk açıklaması bulunur (marka renkleri ve 6 seviye korunur, 2026-12-15).

### 5.5 Vücut ölçüleri ve ilerleme fotoğrafları (2026-12-15, kullanıcı kararı)

- Kaslar bölümünde figürün altında vücut bloğu: Kilo, BMI, Yağ oranı, FFMI kutuları; Ölçüler ve İdeal gelişim
  (Gelişim bölümündeki genel skorun seviyeye göre beklenen hızla karşılaştırması) satırları; ilerleme fotoğrafları.
  BMI profil boyuyla, FFMI ayrıca yağ oranıyla hesaplanır (`BodyComposition`); eksikse tahmin yapılmaz.
- Ölçü Ekle ekranı: tarih, kilo (zorunlu), ön/yan/arka fotoğraf ve 13 çevre ölçüsü (boyun, omuz, göğüs, sağ/sol kol,
  sağ/sol ön kol, bel, kalça, sağ/sol bacak, sağ/sol baldır) + yağ oranı. Çevreler cm saklanır (SchemaV11,
  `body_measurements.*_cm`, schema_35), birim gösterimde çevrilir.
- **İlerleme fotoğrafları yalnızca cihazda** tutulur (`ProgressPhotoStore`, Application Support, dosya koruması):
  sunucuya ve Storage'a gönderilmez, senkronize olmaz; kullanıcı çıkış yaptığında silinir. Bulut yedeği ayrı bir
  gizlilik kararı gerektirir.

## 6. Bilinçli olarak v1.0 dışında bırakılanlar

Apple Watch uygulaması · kardiyo skoru · kamera ile form analizi · APNs push ·
herkese açık küresel sıralama · Android · Core AI'a geçiş · antrenör–öğrenci paneli.

> **2026-11-19:** Beslenme/kalori takibi kullanıcı isteğiyle kapsama alındı (yemek fotoğrafından AI ile kalori/makro,
> hedefe bağlı günlük takip). Tasarım: `docs/superpowers/specs/2026-11-19-food-calorie-tracking-design.md`.
>
> **2026-11-21:** Kullanıcı isteğiyle fotoğraf analizi (kamera + kitaplık) Pro'ya alındı; önceden ücretsiz kullanıcılara günlük
> sınırlı analiz veriliyordu. Metin/ses analizi ücretsiz kalır (sunucu kotası, metin en fazla 300 karakter). Öğün "+" ekranı:
> arama + 25 yaygın yiyecek, kamera, barkod, ses/metin.

## 7. Açık riskler

| Risk | Etki | Önlem |
|---|---|---|
| Salon kullanıcısı kalibrasyonu ilk sürümde yaklaşık | Skor ±10 yüzdelik puan sapabilir | Güven aralığı göster; uygulama verisiyle yeniden kalibre et (P094) |
| Makine/kablo hareketlerinde yük markaya göre değişir | Skor yanıltıcı olabilir | "Düşük güven" etiketi; genel skorda düşük ağırlık |
| Kullanıcı yanlış veri girer (yazım hatası, yarım tekrar) | Skor şişer | %12 üstü sıçrama, onaylanana ya da ikinci bir günde tekrarlanana dek skora girmez (DECISIONS C30) |
| Ucuz LLM sağlayıcısında araç çağırma hataları | Koç yanlış işlem önerir | Sağlayıcı izin listesi + değerlendirme seti + kullanıcı onayı |
| Sağlık benzeri verinin yurt dışına aktarımı | KVKK/GDPR yükümlülüğü | Modele yalnızca anonim özet; açık onay; hukukçu incelemesi |
| App Store incelemesi (AI + abonelik + sağlık) | Yayın gecikmesi | P101–P103 kontrol listesi; inceleme notları ve demo hesabı |

## 8. Kaynaklar

- DeepSeek fiyat/model sayfası: https://api-docs.deepseek.com/quick_start/pricing
- OpenPowerlifting CSV belgeleri: https://openpowerlifting.gitlab.io/opl-csv/bulk-csv-docs.html
- van den Hoek ve ark. 2024: https://pubmed.ncbi.nlm.nih.gov/39060209/
- El kavrama gücü ve allometri (Nevill, Tomkinson): https://acsm.org/handgrip-strength-normalized-body-size/
- free-exercise-db: https://github.com/yuhonas/free-exercise-db
- Apple 5.1.2(i) haberi: https://techcrunch.com/2025/11/13/apples-new-app-review-guidelines-clamp-down-on-apps-sharing-personal-data-with-third-party-ai
- Core AI / Core ML durumu (ikincil kaynak): https://ecorpit.com/core-ai-framework-ios-27-replaces-core-ml/
- XcodeBuildMCP rehberi: https://mcp.directory/blog/xcodebuildmcp-complete-guide-2026
- Strength Level hakkında: https://strengthlevel.pt/sobre

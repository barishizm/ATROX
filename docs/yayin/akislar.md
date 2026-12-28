# Akışlar

23 Aralık 2026, `claude/flows-rebuild`. ☑ bitti · ⛔ sunucu veya sahibinin işi, gerekçesi `docs/BLOCKED.md`'de. "Sorun"
ve "Dokunuş (önce)" sütunları çalışmadan önceki durumdur; yapılanlar "Ne değişti" bölümünde. Dokunuş sayıları önerilen değerler kabul edildiğinde yapılan en az dokunuştur; yazılan harfler sayılmaz.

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
| 1.1 | Karşılama | Açılış → 3 sayfa → hesap ekranı | 3 | Geri kaydırma var | Uygulamayı göstermeden hesap ister; girişe giden yol tanıtımın sonunda | Tek etkileşimli sayfa: "Başla" soruları açar, "Hesabım var" her an görünür. Görseldeki uyku simgesi olmayan bir özelliği gösteriyor, kalkar | ☑ |
| 1.2 | Kurulum soruları | Hesap/misafir → 12 soru → ilk set → sonuç | 20+ | Taslak her adımda saklanır; hatada yeniden dene | Uzun; birim ayrı ekran, amaç çoklu ama tek saklanır, gün sayısı sorulur günler sorulmaz, sonunda program yok | 9 kısa soru, vücut üzerinde seçim, gün seçimi; her seçim ekranda bir şeyi değiştirir | ☑ |
| 1.3 | Ölü soru akışı | `PlanQuizView` | – | – | Hiçbir yerden açılmıyor; odak kas ve sahte "plan hazırlanıyor" beklemesi içinde | Silinir, işe yarayan sorusu 1.2'ye taşınır | ☑ |
| 1.4 | Rızalar | Kurulumun sonu | 3 | Kaydedilemezse hata | Profil daha önce hesaba yazılıyor | Kişisel veri hesaba yazılmadan önce; kutular boş gelir | ☑ |
| 1.5 | İlk Güç Skoru | Cetvelle bir set → sonuç → ödeme duvarı | 3 | "Bilmiyorum" ile geçilir | İyi; geriye dönülemiyor | Geri dönüş eklenir | ☑ |
| 1.6 | İlk program | – | – | – | **Yok.** Yanıtlar verilip boş bir ekrana düşülüyor | Yanıtlardan hazır hafta gösterilir, tek dokunuşla kurulur, atlanabilir | ☑ |
| 1.7 | Hesap açma | Kurulumdan önce zorunlu durak | 1–3 | Hata bandı, ağ yoksa yeniden dene | Değer görülmeden isteniyor; "Hesapsız devam et" iPhone 14'te ekranın altında kalıyor, Apple/Google şifre formundan sonra geliyor | Kurulumdan sonra "Kaydını koru"; geçilebilir, Profil'den her an açılır | ☑ |
| 1.8 | E-posta doğrulama | Kayıt → bekleme → bağlantı | 1 | Yeniden gönder (30 sn) | Posta uygulamasına geçiş yok | Posta uygulaması düğmesi, bağlantıdan dönünce kaldığı yer | ☑ |
| 1.9 | Giriş | "Hesabım var" → Apple/Google/e-posta | 2 | Hata bandı | – | Tek ekran | ☑ |
| 1.10 | Şifre sıfırlama | Giriş → e-posta → bağlantı → yeni şifre | 3 | Yeniden gönder | – | Denetlenir | ☑ |
| 1.11 | Misafir → hesap | Profil kartı, koç ve fotoğraf kapıları | 2 | Aktarılamazsa misafir kalır, veri durur | – | 1.7 ile aynı yol; denetlenir | ☑ |
| 1.12 | 16 yaş altı | Doğum tarihi | 1 | Hiçbir şey saklanmaz | – | Kalır | ☑ |

## 2. Kalori ve beslenme

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar | Durum |
|---|---|---|---|---|---|---|---|
| 2.1 | Hedef kurma | "Günlük hedefi belirle" → hedef kilo, tempo, hareket, mutfak, süre, beslenme, plan | 10 | Geri var; kapanınca baştan başlar | Üç soru kaloriyle ilgisiz; gerekçe yok; hız/taban denetimi zayıf | 1–3 soru, canlı sonuç, "bu sayı nereden geliyor" dökümü | ☑ |
| 2.2 | Hedefin güncel kalması | – | – | – | **Yok.** "Otomatik" hedef donuk | Profil, tartı ve antrenmandan yeniden hesaplanır; nedeni ve geri alma ekranda | ☑ |
| 2.3 | Elle hedef | Menü → elle | 5 | – | 800 kcal'e kadar iniyor | Güvenli tabanın altı kaydedilmez, nedeni yazılır | ☑ |
| 2.4 | Arayıp ekleme | Öğün "+" → ara → "+" | 2–3 | Çevrimdışı uyarısı, elle ekle | Yaygın yiyecekte porsiyon değişmiyor; yanlış ekleme geri alınamıyor | Satıra dokununca porsiyon, eklendikten sonra "Geri al" | ☑ |
| 2.5 | Öğünü tekrarla | – | – | – | **Yok.** Her gün aynı kahvaltıyı yiyen tek tek ekliyor | "Dünkü kahvaltı" tek dokunuş | ☑ |
| 2.6 | Hızlı kalori | Diğer → elle ekle → ad, kalori | 5 | – | Yalnızca sayı bilen için uzun | Aramaya "350" yazınca "350 kcal ekle" satırı | ☑ |
| 2.7 | Barkod | Barkod → tara → düzenle → kaydet | 3 | Bulunamazsa elle | – | Denetlenir | ☑ |
| 2.8 | Fotoğraf (Pro) | Kamera → analiz → düzelt → kaydet | 4 | Yeniden dene, rıza | – | Denetlenir | ☑ |
| 2.9 | Ses/metin | Söyle → analiz → kaydet | 4 | aynı | – | Denetlenir | ☑ |
| 2.10 | Düzeltme ve silme | Öğün → kayıt → değiştir/sil | 3 | – | Silinen geri gelmiyor | "Geri al" çubuğu | ☑ |
| 2.11 | Su | Bardak | 1 | Geri al var | – | Kalır | ☑ |
| 2.12 | Oruç | Başlat → plan → bitir | 2 | Erken bitirmede sorar | 18 yaş altına da açık | 18 yaş altında yok | ☑ |
| 2.13 | Tarifler | Tarifler → tarif → pişir → ekle | 3 | Çevrimdışı yerel liste | Mutfak soruları hedefin içinde | Sorular Tarifler'e taşınır | ☑ |
| 2.14 | Antrenman bağı | – | – | – | **Yok.** Antrenman yapılan gün hiçbir şey değişmiyor | Antrenman payı hedefte ayrı görünür; antrenman günü kartta yazar, iki kez sayılmaz | ☑ |
| 2.15 | Haftalık kalori değerlendirmesi | – | – | – | **Yok** | Bkz. 5.1 | ☑ |

## 3. Antrenman

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar | Durum |
|---|---|---|---|---|---|---|---|
| 3.1 | Şablondan program | Antrenman → şablon → günler → oluştur → bitti | 5 | Kaydedilemezse uyarı | Günler ikinci kez soruluyor; gün adı programın adına yazılıyor ("Push · Pzt"), gün değişince yanlış kalıyor | Günler hazır gelir; ad ile gün ayrılır; odak kas eklenir | ☑ |
| 3.2 | Sıfırdan program | Oluştur → günler → adlar → hareketler | 6+ | aynı | aynı | aynı | ☑ |
| 3.3 | Başlatma | Bugün → başlat | 2 | Yarım kalan antrenman sürer | – | Kalır | ☑ |
| 3.4 | Set kaydı | Halka | **1** | Geri al | – | Artmaz (`BACKLOG.md` tablosu) | ☑ |
| 3.5 | Bitirme | Bitir → Bitir | 2 | Açık set, kısa antrenman, boş | – | Kalır | ☑ |
| 3.6 | Özet | Kendiliğinden → bitti | 1 | Kaydedilemezse açık kalır | Sonraki adım yok; yemekle bağı yok | "Sırada" ve günün protein durumu | ☑ |
| 3.7 | Geçmiş ve düzeltme | Saat simgesi → antrenman → düzenle | 3 | Boş durum, hata | – | Denetlenir | ☑ |
| 3.8 | Süreli hareketler | – | – | – | Kaydedilemiyor | `BLOCKED.md` X6 (sunucu sütunu) | ⛔ X6 |

## 4. Geri kalan ekranlar

| # | Akış | Giriş → adımlar → çıkış | Dokunuş (önce) | Hata, boş, geri | Sorun | Karar ve kanıtı | Durum |
|---|---|---|---|---|---|---|---|
| 4.1 | Güç Skoru | Analiz → skor → hareket | 2 | Skor yoksa maskotlu boş durum | – | Boş durum doğrudan "bu hareketi kaydet"e götürür; UI testi | ☑ |
| 4.2 | Kas ayrıntısı | Analiz → kasa dokun | 2 | Kayıt yoksa sıfırlar | Dört hafta "0" çubuk boş grafik gibi | Veri yoksa grafik yerine ne yapılacağı yazar | ☑ |
| 4.3 | Gelişim ve içgörüler | Analiz → sekme → aralık | 2 | Boş durum | – | Grafik seçimi ve boş durum denetlenir; görüntü | ☑ |
| 4.4 | Ölçüm ekleme | Ölçümler → + → kaydet | 3 | Kaydedilemezse uyarı | Tartı kalori hedefine yansımıyor | 2.2; birim testi | ☑ |
| 4.5 | Koç rızası | Koç → oku → kabul | 2 | Şimdi değil | – | Metin değişmez; reddedince uygulama çalışır, `CoachUITests` | ☑ |
| 4.6 | Koç sohbeti ve öneri | Yaz → gönder → öneriyi uygula | 3 | Kota, ağ, durdurma | Hedef kiloyu ve odak kasları bilmiyor | Sunucu göçü ve bağlam yazılır, `BLOCKED.md` | ☑, sunucusu ⛔ X18 |
| 4.7 | Sosyal profil açma | Profil → oluştur → kullanıcı adı | 3 | Ad alınmışsa uyarı | Aynı davet kartı üç ekranda | Kart bir kez; kişi bul ekranı doğrudan oluşturmaya açılır | ☑ |
| 4.8 | Kişi bul, takip, sıralama | Profil → kişi ekle → ara → takip | 4 | Boş kürsü | Profili olmayana neredeyse boş sayfa | 4.7 ile birlikte; `SocialModelTests` | ☑ |
| 4.9 | Şikâyet ve engelleme | Profil sayfası → ⋯ | 3 | Hata uyarısı | – | Korunur; `SocialModelTests` | ☑ |
| 4.10 | Abonelik, geri yükleme | Ayarlar → Abonelik → dene | 3 | Ürün gelmezse yeniden dene | Bir şeyi satın alırken alt çubuk açık kalıyor | Alt çubuk gizlenir; `PaywallTests` | ☑ |
| 4.11 | Profil düzenleme | Profil → Ayarlar → düzenle → kaydet | 4 | Kaydedilemezse uyarı | Odak kas ve antrenman günleri yok | Eklenir; `ProfileUITests` | ☑ |
| 4.12 | Ayarlar | Profil → dişli | 2 | – | Antrenman ayarları telefon değişince kaybolur | `user_settings` satırına bağlanır; birim testi | ☑ |
| 4.13 | Dışa aktarma, içe aktarma | Ayarlar → dosya | 3 | Bozuk dosyada hata | – | `ImportTests`, `ImportModelTests`; görüntü | ☑ |
| 4.14 | Çıkış | Ayarlar → çıkış → onay | 3 | Bekleyen kayıt varsa söyler | – | `AccountModelTests` | ☑ |
| 4.15 | Hesap silme | Ayarlar → sil → uyarı → kelime | 5 | Yeniden dene | – | Korunur; `testDeletingTheAccountNeedsTheWordAndSignsOut` | ☑ |
| 4.16 | Bildirimler | Dinlenme sayacı, haftalık özet | – | İzin yoksa çalışmaya devam eder | Hatırlatma yok; dinlenme bildirimi antrenmanı açmıyor | 5.2; `NotificationRouter` testi | ☑ |
| 4.17 | Widget, kısayol, canlı etkinlik | Ana ekran | 1 | Oturum yoksa boş | – | `WidgetSupportTests`, `LiveActivityTests` | ☑ |

## 5. Eksik akışlar

| # | Akış | Hangi ihtiyacı çözer | Durum |
|---|---|---|---|
| 5.1 | Haftalık kalori değerlendirmesi | Formül kişiye göre yanılır. Kayıtlı yemek ve tartı eğiliminden gerçek tüketim tahmin edilir, hedef küçük adımla düzeltilir; kullanıcı onaylar | ☑ |
| 5.2 | Antrenman günü hatırlatması | Plan var ama kimse hatırlatmıyor. Kapalı gelir, kurulumda ve Ayarlar'da sorulur | ☑ |
| 5.3 | Kilo hedefinin ilerlemesi | Hedef kilo soruluyor, sonra hiç görülmüyor | ☑ |

Eklenmeyecekler: ceza veya seri kaybı bildirimi (utandırır), topluluk akışı (moderasyon yükü), yemek planı/alışveriş listesi (yeni
sunucu ve içerik; tarifler ihtiyacın çoğunu karşılıyor).

## Ne değişti

Görüntüler Git geçmişinde: [`akislar/once/` ve `sonra/`](https://github.com/barishizm/ATROX/tree/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar), aynı adla. Testleri CI koşar.

| # | Önce | Sonra | Test |
|---|---|---|---|
| 1.1 | Üç tanıtım sayfası | "Ne kadar güçlüsün?": cetveli çevirince gerçek model örnek kişinin skorunu verir. "Hesabım var" aynı ekranda | `testTheRulerOfTheWelcomeScreenMovesTheScore` |
| 1.2 | 12 soru, birim ayrı ekran, gün sayısı | 10 kısa soru; tek seçimde sayfa kendiliğinden ilerler, günler haftada, odak kas ve ağrı vücutta seçilir | `testQuestionsAdvanceOneAtATimeAndBackReturns`, `OnboardingViewModelTests` |
| 1.3 | Açılmayan `PlanQuizView` | Silindi; odak kas sorusu 1.2'de | – |
| 1.4 | Profil rızadan önce yazılıyordu | Kabul edilene kadar yanıtlar cihazda taslak | `answersAreSavedWithTheConsentAndNotBefore` |
| 1.5 | Geri dönülemiyordu | Geri düğmesi var; skor, dokunulan ağırlıkla aynı | `testFirstScoreIsRevealedAndTheOfferCloses` |
| 1.6 | Boş ekran | Yanıtlardan yapılmış hafta: gün, hareket sayısı, odak seti, iki seçenek, hatırlatma anahtarı | `testTheAnswersBecomeAProgram` |
| 1.7 | Hesap, uygulama görülmeden isteniyordu | Son sayfada "Kaydını koru", geçilebilir | `testANewPersonStartsWithoutAnAccount`, `testTheAccountOfferCanBeDeclined` |
| 1.8 | Posta uygulamasını kullanıcı arıyordu | "Posta uygulamasını aç"; birden çok posta uygulaması varsa seçtirir | `testEmailSignUpLeadsToVerificationScreen` |
| 1.9 | Şifre formu önde | Apple, Google, e-posta sırasıyla tek ekran | `testHavingAnAccountLeadsToSignInAndOnToRegister` |
| 1.10 | Çalışıyordu | Kod okundu, değişmedi | `testForgotPasswordShowsConfirmation`, `PasswordRecoveryModelTests` |
| 1.11 | Kurulum yanıtları hesaba geçmiyordu | Yanıtlar, ilk set ve program hesaba taşınır | `LocalAccountTransferTests` |
| 1.12 | 16 yaş altı durur | Aynı | `OnboardingViewModelTests` |
| 2.1 | 7 adım, gerekçesiz sayı | Bir kadran ve en çok üç soru; "Bu sayı nereden geliyor" her payı ve kaynağı gösterir. Hedef yoksa önce tanıtım ve izinler gelir, kaldığı sayfadan sürer (KARARLAR 16n) | `testATargetIsWorkedOutFromTheProfileAndMovedWithTheDial`, `testTheSetupOpensByItselfAndGoesOnWhereItWasLeft` |
| 2.2 | "Otomatik" hedef donuktu | Kilo, boy, yaş veya antrenman 50 kcal oynatınca değişir, nedenini yazar, geri alınır | `aRealChangeMovesTheTargetAndSaysWhy`, `undoKeepsTheOldNumbersForGood` |
| 2.3 | 800 kcal'e iniyordu | Kadın 1200, erkek 1500 kcal'in ve dinlenme enerjisinin altı kaydedilmez | `nothingBelowTheFloorIsSaved` |
| 2.4 | Porsiyon değişmiyordu | Satır porsiyon cetveli açar; "+" hâlâ tek dokunuş; 8 saniye "Geri al" | `testAnotherPortionIsLoggedAndTakenBack` |
| 2.5 | Yoktu | "Dünkü gibi" öğünü tek dokunuşla ekler | `NutritionQuickTests` |
| 2.6 | 5 dokunuş | Aramaya sayı yazılınca "350 kcal ekle" | `testATypedNumberIsLoggedAsCalories` |
| 2.7 | Sistem tarayıcısı, tek okuma | Yeni kamera: denetim basamağı, numarayı elle yazma, ağ hatasında yeniden deneme, ekleyip taramaya devam | `testAScannedProductIsAddedInTwoTouches`, `testATypedNumberKeepsItsAnswerWhileThePackageLiesThere` |
| 2.8 | Kesintiden sonra donan kamera, düzeltilemeyen tahmin | Baştan yazıldı: odak, yakınlaştırma, fener, 0,9 sn geri alma, karanlık veya bulanık karede uyarı, her yiyeceğe cetvel, eksik yiyecek, not | `testAPhotoBecomesAMealThatWasCheckedFirst`, `FoodCaptureTests` |
| 2.9 | Ayrı sonuç ekranı | Fotoğrafla aynı onay sayfası | `FoodCaptureTests` |
| 2.10 | Silinen geri gelmiyordu | "Geri al" çubuğu | `testALoggedFoodIsDeletedFromItsForm`, `NutritionQuickTests` |
| 2.11 | 35 ml/kg, kaynaksız | İçecek hedefi EFSA 2010'a dayanır | `WaterUnitTests` |
| 2.12 | 18 yaş altına da açıktı | 18 yaş altında yok | `fastingIsNotOfferedUnder18` |
| 2.13 | Mutfak soruları hedefin içindeydi | Tarifler'de sorulur | `RecipeRecommenderTests` |
| 2.14 | Bağ yoktu | Antrenman payı hedefin dökümünde ayrı satır; "yakılan" sayısı hedefin bunu içerdiğini söyler | `thenTheLastFourWeeksCount` |
| 2.15 | Yoktu | 5.1 | – |
| 3.1–3.2 | Günler ikinci kez soruluyor, ad "Push · Pzt" kalıyordu | Günler profilden gelir, ad ile gün ayrı, odak kasa ek set | `testATemplateBecomesTheWeek`, `focusMusclesOfTheProfileAddSets` |
| 3.3–3.5 | Set tek dokunuş | Aynı; `docs/BACKLOG.md` tablosu değişmedi | `testStartCompleteThreeSetsAndFinish` |
| 3.6 | "Bitti" ile kapanıyordu | Sıradaki gün ve bugünün protein durumu, günlüğe tek dokunuş | `testTheSummaryLeadsToTheNextWorkoutAndTheDiary` |
| 3.7 | Çalışıyordu | Geçmiş güne "Set ekle" düğmesi ortak bileşen oldu | `WorkoutHistoryTests`, `HistoryModelTests` |
| 4.1 | Boş skor sayfası | Seti o sayfada alır, skor hemen başlar | `testAScoreStartsWithASetLoggedOnItsPage` |
| 4.2 | Dört boş çubuk | Dört haftadır çalışmayan kas için üç hareket önerir | `testAnUntrainedMuscleNamesExercises` |
| 4.3 | Açık sayfa eski kalıyordu | Yeni antrenmanı izler; kopuk geçmiş bağlantısı düzeldi | `testTheHistoryOfAnExerciseOpensFromAnalysis`, `ProgressModelTests` |
| 4.4 | Tartı kaloriye yansımıyordu | Hedefi günceller | `theTargetMovesWithTheWeightAndSaysWhy` |
| 4.5 | – | Akış aynı; metin hedef kiloyu ve odak kasları da sayar | `testNothingIsShownBeforeConsentAndDecliningExplains` |
| 4.6 | Hedef kilo ve odak kas bilinmiyordu | Göç ve işlev yazıldı, bayrak kapalı | `CoachTests`, Edge Functions ve pgTAP testleri |
| 4.7–4.8 | Aynı davet üç sayfada | "Kişi bul" doğrudan profil formunu açar | `testFindingPeopleWithoutAProfileStartsWithTheForm` |
| 4.9 | Çalışıyordu | Değişmedi | `SocialModelTests` |
| 4.10 | Alt çubuk satın almada duruyordu | Çekilir | `testTheTabsStepAsideWhereProIsBought` |
| 4.11 | Gün ve odak kas yoktu | Eklendi | `testTrainingDaysAndFocusMusclesAreSaved` |
| 4.12 | Ayarlar telefonla kayboluyordu | Hesabı izler | `DeviceSettingsTests` |
| 4.13–4.15 | Çalışıyordu | Değişmedi; çıkışta hatırlatmalar da silinir | `ImportModelTests`, `AccountModelTests`, `testDeletingTheAccountNeedsTheWordAndSignsOut` |
| 4.16 | Bildirim ilgili sayfayı açmıyordu | Açar; kaydedilmemiş bir şey yoksa üstteki sayfayı kapatır | `NavigationTests`, `DeepLinkRouterTests` |
| 4.17 | Çalışıyordu | Değişmedi | `WidgetSupportTests`, `LiveActivityTests` |
| 5.1 | Yoktu | Dört haftanın yemeği ile tartı eğilimini karşılaştırır, küçük bir düzeltme önerir; onaysız uygulanmaz | `testTheWeeklyLookBackMovesTheTargetOnlyWhenAskedTo`, `EnergyCheckInTests` |
| 5.2 | Yoktu | Kapalı gelir, saat seçilir, antrenman yapılan gün susar | `testTheTrainingReminderIsOffUntilItIsWanted`, `TrainingReminderTests` |
| 5.3 | Hedef kilo hiç görünmüyordu | İlerleme çubuğu ve aralık olarak tahmini tarih; varınca açık biter | `progressRunsFromStartToGoal`, `theForecastIsARange` |

## Görüntüler

- Görüntüler ve videolar depodan kaldırıldı, [Git geçmişinde](https://github.com/barishizm/ATROX/tree/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/akislar) duruyor.
- Önce: `docs/yayin/akislar/once/` (57 ekran), sonra: `docs/yayin/akislar/sonra/` (65 ekran ve dört Duo sayfası). iPhone 14, TR, demo hesabı.
- Video: `docs/yayin/akislar/video/setup.mp4` (karşılamadan ilk programa), `photo2.mp4` (deklanşörden öğüne), `checkin.mp4` (haftalık
  değerlendirme). Fotoğraf videosundaki kare ve tahmin simülatörün örnek verisidir; gerçek analiz değildir.
- iPhone Duo: `docs/yayin/akislar/sonra/duo-*.jpg` (sekmeler, kurulum, kamera), uygulama içi deneme penceresinde 951×669.

## Kaynaklar (rakipler)

[MacroFactor algoritması](https://macrofactor.com/macrofactors-algorithms-and-core-philosophy/) ·
[MacroFactor, eksik kayıt](https://help.macrofactorapp.com/en/articles/29-how-do-macrofactors-coaching-algorithms-deal-with-partially-logged-days) ·
[Fitbod, Hevy, Strong karşılaştırması](https://askvora.com/compare/fitbod-vs-strong-vs-hevy) ·
[Cal AI incelemesi](https://asoitis.com/case-studies/cal-ai)

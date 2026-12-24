# Ekran envanteri (başlangıç durumu)

Ölçülen sürüm: `origin/main` fbcae6e. Ekran başına bir görüntü, Türkçe ve İngilizce: 139 ekran, 278 görüntü (`once/tr`, `once/en`).
iPhone 14, koyu görünüm, varsayılan yazı boyutu, bellekteki deneme hesabı.

## Nasıl ölçüldü

- **Kelime**: görüntüdeki yazı macOS metin tanıma ile okundu (`tools/autopilot/words.swift`), harfli kelimeler sayıldı. Yalnızca ekranda
  görünen bölüm sayılır; sayfanın devamı ayrı satırdır (`-1`, `-2`). Tanıma tek tük harf kaçırır, iki dil arasındaki küçük fark anlamlı değildir.
- **Stil**: ekranı çizen dosyalardaki farklı yazı tanımı sayısı (`tools/autopilot/inventory.py`). Ortak parçalar (kart, düğme, sekme
  çubuğu) sayılmaz. Dosyanın bütün hâlleri sayıldığı için tek görüntüdekinden fazladır; ekranlar arası karşılaştırma içindir.
- **Uzun metin**: String Catalog'da 60 karakteri aşan ve bu görüntüde görünen metin sayısı.
- **Gereksiz metin**: görüntüde duran ve bu çalışmada silinen ya da kısaltılan metin. Karar kuralı `arastirma.md` §6: başlığı tekrar
  ediyorsa silinir, karar değiştiriyorsa kısalır. Kalan metinler gözden geçirildi, dokunulmadı.

## Başlangıç bulguları

| Görevdeki bulgu | Sonuç |
|---|---|
| `DSFont` başlık ve rakamda ağır, sıkışık yazı kullanıyor | Doğru: `display`, `title`, `numeric*` ve `dsHero` condensed, kalınlık bold–black. |
| `dsHero` 52 pt | Varsayılanı 52. Gerçekte 34 ile 128 arasında 15 ayrı boy kullanılmış. |
| `.system(size:` 70'ten fazla yerde | Doğru: 76 satır. |
| Dil başına ~280 metin 60 karakterden uzun, 112'si 100'den | TR 286, EN 285; 100'den uzun 114. Bunların 25'i koçun hazır soruları (kullanıcı adına yazılan, ekranda kısaltılmış görünen istem). |

## Ekranlar

### Giriş

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| account-new | SyncStatusCard | 4 | 6 | 11 | 0 | 0 | "Cevapların kaydediliyor, birazdan başlıyoruz." → silindi |
| auth-methods | WelcomeView, AuthComponents | 12 | 37 | 37 | 1 | 1 | "Antrenmanların bu iPhone'da kalır. Hesabı sonra da açabilirsin." → "Her şey bu iPhone'da kalır. Hesabı sonra da açabilirsin." |
| auth-reset | PasswordResetView, AuthComponents | 8 | 14 | 16 | 0 | 0 | "Sıfırlama bağlantısı gönder" → "Bağlantı gönder"<br>"E-postanı gir, sana bir sıfırlama bağlantısı gönderelim." → "Sana bir sıfırlama bağlantısı göndeririz." |
| auth-signin | EmailSignInView, AuthComponents | 8 | 13 | 11 | 0 | 0 | – |
| auth-signin-methods | WelcomeView, AuthComponents | 12 | 30 | 28 | 0 | 0 | – |
| auth-signup | EmailSignUpView, AuthComponents | 7 | 26 | 27 | 0 | 0 | "E-postanı gir. Doğrulaman için bir bağlantı göndereceğiz." → "Doğrulama için bir bağlantı göndeririz." |
| auth-verify | VerificationPendingView, AuthComponents | 9 | 33 | 34 | 1 | 1 | "Doğruladım, giriş yap" → "Doğruladım, gir"<br>"%@ adresine bir doğrulama bağlantısı gönderdik. Tamamlamak için bağlantıyı bu cihazda aç." → "%@ adresine bir bağlantı gönderdik. Bu cihazda aç."<br>"Bulamadın mı? Spam klasörüne de bak." → "Bulamadın mı? Spam'e bak." |
| auth-welcome | WelcomeView | 7 | 41 | 45 | 1 | 1 | "Örnek kişi: 30 yaşında, %1$@. Bu setle ağırlık çalışan benzer 100 kişiden %2$lld kişiyi…" → "Örnek: 30 yaş, %1$@. Ağırlık çalışan benzer 100 kişiden %2$lld kişiyi geçer." |

### Kurulum

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| onboarding-account | OnboardingFlowView, OnboardingEndSteps | 6 | 39 | 46 | 0 | 0 | "Antrenmanların yalnızca bu iPhone'da" → "Yalnızca bu iPhone'da"<br>"Yemeğinin fotoğrafından kalori" → "Fotoğraftan kalori"<br>"Şu an her şey yalnızca bu iPhone'da duruyor." → "Şu an yalnızca bu iPhone'da."<br>"Telefonunu değiştirsen de antrenmanların gelir" → "Yeni telefonunda da antrenmanların"<br>"AI koç antrenmanlarını okuyup cevap verir" → "Antrenmanlarını okuyan AI koç"<br>"Yemeğinin fotoğrafından kalori tahmini alırsın" → "Yemek fotoğrafından kalori tahmini" |
| onboarding-birth | OnboardingFlowView, OnboardingSteps | 10 | 32 | 36 | 0 | 0 | "Gücün, senin yaşındaki kişilerle karşılaştırılır." → "Yaşıtlarınla karşılaştırılırsın."<br>"Doğum tarihin nedir?" → "Doğum tarihin" |
| onboarding-body | OnboardingFlowView, OnboardingSteps | 10 | 27 | 29 | 0 | 0 | – |
| onboarding-contribution | OnboardingFlowView, OnboardingConsentSteps | 8 | 38 | 46 | 1 | 1 | – |
| onboarding-equipment | OnboardingFlowView, OnboardingTrainingSteps | 8 | 39 | 40 | 0 | 0 | "Makineler, kablolar, barlar ve dambıllar." → silindi<br>"Bar, plakalar ve rack ya da bank." → silindi<br>"Bir çift ya da set dambıl." → silindi<br>"Gerçekten yapabileceğin hareketleri önereceğiz." → silindi<br>"Hangi ekipmana erişimin var?" → "Ekipmanın" |
| onboarding-experience | OnboardingFlowView, OnboardingTrainingSteps | 8 | 38 | 42 | 0 | 0 | "Sağlam bir temel var, ilerleme yavaşladı." → silindi<br>"Düzenli antrenman yapıyorum, hızlı ilerliyorum." → silindi<br>"Yıllardır düzenli ve planlı antrenman." → silindi<br>"Ne kadar deneyimlisin?" → "Deneyimin"<br>"Temel hareketleri öğreniyorum." → silindi |
| onboarding-focus | OnboardingFlowView, OnboardingTrainingSteps | 8 | 19 | 24 | 0 | 1 | "En fazla üç kasa dokun. Programın onlara fazladan set verir." → "En fazla üç kas fazladan set alır."<br>"Seçmezsen her yeri dengeli çalıştırırız." → "Seçim yok: her yer dengeli" |
| onboarding-frequency | OnboardingFlowView, OnboardingTrainingSteps | 8 | 18 | 22 | 0 | 0 | "Gerçekten gidebileceğin günleri seç." → silindi<br>"Hangi günler antrenman yaparsın?" → "Antrenman günlerin"<br>"Hangi günler antrenman yapacaksın?" → "Hangi günler?" |
| onboarding-goal | OnboardingFlowView, OnboardingTrainingSteps | 8 | 39 | 45 | 1 | 1 | "Kasını koruyarak yağ oranını düşür." → silindi<br>"Formda, aktif ve sağlıklı kal." → silindi<br>"Kas kütlesi ve hacim kazan." → silindi<br>"Zamanla daha ağır kaldır." → silindi<br>"Programın ve kalori hedefin buna göre kurulur. Sonra değiştirebilirsin." → "Sonra değiştirebilirsin."<br>"Asıl amacın ne?" → "Amacın" |
| onboarding-lifts | OnboardingFlowView, FirstScoreSteps | 14 | 43 | 51 | 1 | 0 | "Hatırladığın tek bir set yeter." → "Tek bir set yeter."<br>"Cinsiyeti, yaşı ve kilosu seninle aynı, ağırlık çalışan 100 kişi" → "Cinsiyeti, yaşı ve kilosu aynı, ağırlık çalışan 100 kişi"<br>"Cetveli çevir; ağırlık doğruysa üstüne dokun." → "Cetveli çevir ya da ağırlığa dokun." |
| onboarding-lifts-set | OnboardingFlowView, FirstScoreSteps | 14 | 35 | 39 | 1 | 0 | "Hatırladığın tek bir set yeter." → "Tek bir set yeter." |
| onboarding-limits | OnboardingFlowView, OnboardingTrainingSteps | 8 | 27 | 27 | 1 | 1 | "Dokunduğun yeri zorlayan hareketlerin yerine başkasını koyarız. Ağrın sürüyorsa bir uzm…" → "Ağrıyan yere dokun, o hareketleri değiştirelim. Ağrın sürüyorsa bir uzmana danış." |
| onboarding-name | OnboardingFlowView, OnboardingSteps | 10 | 8 | 12 | 0 | 0 | "Seni karşılarken kullanacağız." → silindi |
| onboarding-program | OnboardingFlowView, OnboardingEndSteps | 6 | 48 | 63 | 0 | 0 | "Haftada %1$lld gün · yaklaşık %2$lld dk" → "Haftada %1$lld gün · %2$lld dk"<br>"Yanıtlarına göre seçtik. Her şeyini sonra değiştirebilirsin." → "Her şeyini sonra değiştirebilirsin." |
| onboarding-result | OnboardingFlowView, FirstScoreSteps | 14 | 34 | 37 | 1 | 0 | "Bu ilk tahmin. Kaydettiğin her antrenmanla netleşir." → "İlk tahmin. Antrenmanlarınla netleşir." |
| onboarding-sex | OnboardingFlowView, OnboardingSteps | 10 | 19 | 33 | 1 | 1 | "Gücünü ve kalori ihtiyacını aynı cinsiyetteki kişilere göre hesaplarız. Belirtmezsen ik…" → "Güç ve kalori hesabı için. Belirtmezsen ikisinin ortalamasını kullanırız." |
| onboarding-terms | OnboardingFlowView, OnboardingConsentSteps | 8 | 24 | 32 | 0 | 0 | – |

### Antrenman

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| workout | WorkoutRootView, WorkoutTodayViews, TrainingArt, MiniWorkoutBar | 17 | 32 | 34 | 0 | 0 | "Bu haftaki antrenmanlar: %lld" → silindi |
| workout-1 | WorkoutRootView, WorkoutTodayViews, TrainingArt, MiniWorkoutBar | 17 | 54 | 53 | 0 | 0 | – |
| workout-addset | AddSetSheet | 7 | 36 | 36 | 0 | 0 | – |
| workout-create | WorkoutCreateView, TrainingArt | 5 | 34 | 39 | 0 | 0 | "Programı atla, hemen tek seferlik bir antrenman kaydet." → silindi<br>"Programına isim ver, günleri ve hareketleri kendin ekle." → silindi<br>"Nasıl başlamak istersin?" → silindi<br>"Sana uygun hazır bir programdan başla." → silindi |
| workout-custom | CustomExerciseFormView | 1 | 45 | 40 | 0 | 0 | – |
| workout-day | RoutineDayView, RoutineEditorView | 12 | 38 | 39 | 0 | 0 | "Canlı antrenmanı başlat" → "Antrenmanı başlat" |
| workout-detail | WorkoutDetailView | 7 | 30 | 33 | 0 | 0 | – |
| workout-exercise | ExerciseDetailView | 7 | 33 | 32 | 0 | 0 | – |
| workout-exercise-1 | ExerciseDetailView | 7 | 13 | 13 | 0 | 0 | "Tüm geçmiş ve grafik" → "Geçmiş ve grafik" |
| workout-exercise-history | ExerciseHistoryView | 7 | 39 | 37 | 0 | 0 | – |
| workout-exercise-sheet | RoutineExerciseSheet | 0 | 28 | 27 | 0 | 0 | – |
| workout-filter | LibraryView | 6 | 42 | 38 | 0 | 0 | – |
| workout-finish | FinishWorkoutSheet | 3 | 55 | 60 | 1 | 1 | – |
| workout-history | HistoryView, MonthCalendarView | 7 | 69 | 68 | 0 | 0 | – |
| workout-import | ImportView | 7 | 44 | 63 | 2 | 2 | "Dosyanın kendisi bu iPhone'da okunur, yüklenmez." → "Dosya bu iPhone'da okunur, yüklenmez."<br>"Strong veya Hevy'de kaydettiğin antrenmanları ekle. Rekorların ve Güç Skorun hepsinden…" → "Strong veya Hevy'deki antrenmanlarını getir."<br>"Geçmişini yanında getir" → "Geçmişini getir"<br>"Settings › Export & Import Data › Export Workouts, sonra dosyayı kaydet" → "Settings › Export & Import Data › Export Workouts"<br>"Settings › Export Strong Data, sonra dosyayı kaydet" → "Settings › Export Strong Data" |
| workout-keypad | WorkoutKeypadView, ActiveWorkoutView+Rows | 7 | 52 | 53 | 0 | 0 | – |
| workout-library | LibraryView | 6 | 35 | 35 | 0 | 0 | – |
| workout-live | ActiveWorkoutView, ActiveWorkoutView+Rows, RestTimerView | 16 | 45 | 44 | 0 | 0 | – |
| workout-live-rest | ActiveWorkoutView, ActiveWorkoutView+Rows, RestTimerView | 16 | 69 | 69 | 0 | 0 | – |
| workout-mini | WorkoutRootView, WorkoutTodayViews, TrainingArt, MiniWorkoutBar | 17 | 33 | 38 | 0 | 0 | – |
| workout-pick | LibraryView | 6 | 37 | 39 | 0 | 0 | – |
| workout-program | RoutineDayView, RoutineEditorView | 12 | 22 | 26 | 0 | 0 | – |
| workout-programs | WorkoutRootView, WorkoutTodayViews, TrainingArt, MiniWorkoutBar | 17 | 20 | 20 | 0 | 0 | – |
| workout-rest-stage | RestStageView | 5 | 26 | 28 | 0 | 0 | – |
| workout-setup | ProgramSetupSheet | 7 | 34 | 40 | 1 | 1 | "Hangi günler antrenman yaparsın?" → "Antrenman günlerin"<br>"En fazla %lld gün seç. Günü olmayan antrenman programında bekler." → "En fazla %lld gün. Kalanı programlarında bekler."<br>"Hangi günler antrenman yapacaksın?" → "Hangi günler?" |
| workout-setup-1 | ProgramSetupSheet | 7 | 34 | 40 | 1 | 1 | "Hangi günler antrenman yaparsın?" → "Antrenman günlerin"<br>"En fazla %lld gün seç. Günü olmayan antrenman programında bekler." → "En fazla %lld gün. Kalanı programlarında bekler."<br>"Hangi günler antrenman yapacaksın?" → "Hangi günler?" |
| workout-share | ShareCardSheet | 4 | 29 | 31 | 0 | 0 | – |
| workout-summary | WorkoutSummaryView, WorkoutSummaryScore, WorkoutSummaryNext | 17 | 22 | 26 | 0 | 0 | – |
| workout-summary-1 | WorkoutSummaryView, WorkoutSummaryScore, WorkoutSummaryNext | 17 | 23 | 26 | 0 | 0 | – |
| workout-template | TemplateListView | 7 | 51 | 43 | 0 | 0 | – |
| workout-templates | TemplateListView | 7 | 44 | 54 | 0 | 0 | "Haftada %1$lld gün · yaklaşık %2$lld dk" → "Haftada %1$lld gün · %2$lld dk" |
| workout-weekly | WeeklySummaryView | 5 | 28 | 30 | 1 | 1 | "Bu hafta antrenman yok, sorun değil. Yeniden başlamak için kısa bir antrenman yeter." → "Kısa bir antrenman yeter."<br>"Yeniden başlamak için güzel bir an" → "Yeniden başla"<br>"Bugünün antrenmanına git" → "Bugünün antrenmanı" |

### Kalori ve tarifler

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| capture-barcode | FoodCaptureView, MealEstimateView | 12 | 20 | 28 | 0 | 1 | "Kamera başlatılamadı. Galeriden bir fotoğraf seçebilirsin." → "Galeriden bir fotoğraf seç."<br>"Taramak için barkodu çerçevenin içine getir." → "Barkodu çerçeveye getir." |
| capture-estimate | FoodCaptureView, MealEstimateView | 12 | 35 | 34 | 0 | 0 | – |
| capture-photo | FoodCaptureView, MealEstimateView | 12 | 20 | 29 | 1 | 1 | "Kamera başlatılamadı. Galeriden bir fotoğraf seçebilirsin." → "Galeriden bir fotoğraf seç."<br>"Çektiğin fotoğraf kalori tahmini için yapay zekâya gönderilir." → "Fotoğrafın kalori tahmini için yapay zekâya gönderilir." |
| nutrition | NutritionRootView, NutritionHeader, NutritionSummaryCard, NutritionMealsCard | 13 | 36 | 34 | 0 | 0 | – |
| nutrition-1 | NutritionRootView, NutritionHeader, NutritionSummaryCard, NutritionMealsCard | 13 | 19 | 18 | 0 | 0 | – |
| nutrition-addfood | AddFoodView, PortionSheet | 14 | 63 | 58 | 0 | 0 | – |
| nutrition-calendar | NutritionSheets | 4 | 60 | 59 | 0 | 0 | – |
| nutrition-checkin | CheckInView | 8 | 50 | 69 | 2 | 2 | "Kayıtlarına göre günde harcadığın" → "Günde harcadığın"<br>"Yaklaşık ±%lld kcal yanılabilir" → "±%lld kcal yanılabilir"<br>"Kayıtlarına göre formülün dediğinden günde yaklaşık %lld kcal az harcıyorsun." → "Formülden günde yaklaşık %lld kcal az."<br>"Kayıtlarına göre formülün dediğinden günde yaklaşık %lld kcal fazla harcıyorsun." → "Formülden günde yaklaşık %lld kcal fazla."<br>"Hedefin biraz iner." → "Hedefin iner." |
| nutrition-checkin-1 | CheckInView | 8 | 76 | 95 | 2 | 2 | "Eksik yazdığın bir günü çıkarmak ya da geri almak için dokun." → "Eksik yazdığın günü çıkarmak için dokun." |
| nutrition-checkin-early | CheckInView | 8 | 17 | 25 | 1 | 1 | "Önce hesaplanan bir hedef gerekiyor" → "Hesaplanan hedef gerekiyor"<br>"Günlük hedefini profilinden hesaplat, dört hafta sonra burada değerlendirelim." → "Önce günlük hedefini belirle, dört hafta sonra bakalım." |
| nutrition-consent | FoodConsentView | 7 | 132 | 165 | 6 | 6 | – |
| nutrition-consent-1 | FoodConsentView | 7 | 112 | 147 | 5 | 5 | – |
| nutrition-fast-plan | NutritionSheets | 4 | 46 | 52 | 1 | 1 | – |
| nutrition-manual | ManualFoodView | 0 | 26 | 25 | 0 | 0 | – |
| nutrition-meal | NutritionMealsCard | 6 | 12 | 12 | 0 | 0 | – |
| nutrition-plan-1 | NutritionPlanView | 10 | 32 | 48 | 0 | 1 | "Antrenman dışında günün nasıl geçiyor?" → "Antrenman dışında günün nasıl?"<br>"Antrenmanlarını ayrıca sayıyoruz, burada düşünme." → "Antrenmanlar ayrıca sayılır."<br>"Kısa yürüyüşler, ev işleri" → "Kısa yürüyüş, ev işi" |
| nutrition-plan-2 | NutritionPlanView | 10 | 36 | 44 | 0 | 0 | "Bu sayı nereden geliyor?" → "Bu sayı nereden?" |
| nutrition-plan-3 | NutritionPlanView | 10 | 53 | 71 | 1 | 1 | "Beslenme önerilerinin kaynakları" → "Kaynaklar"<br>"Bu sayı nereden geliyor?" → "Bu sayı nereden?" |
| nutrition-portion | AddFoodView, PortionSheet | 14 | 34 | 30 | 0 | 0 | – |
| nutrition-promo | FoodProPromoView | 4 | 29 | 36 | 1 | 1 | "Fotoğraf çek; yiyecekleri, porsiyonları ve makroları tahmin olarak gör. Kaydetmeden önc…" → "Tek fotoğraftan yiyecek, porsiyon ve makro tahmini." |
| nutrition-sources | NutritionPlanView | 10 | 116 | 139 | 6 | 5 | "Dinlenme enerjisi: Mifflin–St Jeor denklemi, 19 yaş ve üstü. 16–18 yaş için Schofield d…" → "Dinlenme enerjisi: 19 yaştan itibaren Mifflin–St Jeor, 16–18 yaşta Schofield (FAO/WHO/U…"<br>"Antrenman: direnç antrenmanı 3,5 MET. Dinlenme payını çıkarıp dakikalarınla ve kilonla…" → "Antrenman: 3,5 MET eksi dinlenme payı, çarpı dakika ve kilo."<br>"Süre tahmini bir aralıktır, çünkü kilo değişimi zamanla yavaşlar." → "Süre bir aralıktır; kilo değişimi zamanla yavaşlar."<br>"Haftalık değerlendirme, yediklerini dört haftalık tartı eğilimiyle karşılaştırır (Hall…" → "Haftalık değerlendirme: yediklerin ve dört haftalık tartın (Hall ve Chow 2011)." |
| nutrition-streak | NutritionStreakSheet | 8 | 56 | 56 | 1 | 1 | "Bir gün, herhangi bir yemek kaydettiğinde sayılır. Bir günü tamamen boş geçersen seri s…" → "Bir yemek kaydı yeter. Boş geçen gün seriyi sıfırlar." |
| nutrition-text | TextMealView | 4 | 19 | 21 | 0 | 0 | "Ne yediğini anlat" → "Ne yedin?"<br>"örn. Bir kahve ve bir küçük tereyağlı kruvasan" → "örn. bir kahve ve bir kruvasan" |
| nutrition-typed | TypedTargetView | 1 | 21 | 23 | 0 | 0 | – |
| nutrition-water | NutritionTrackerCards | 10 | 26 | 25 | 0 | 0 | – |
| recipe | RecipeDetailView | 14 | 31 | 33 | 0 | 0 | "Günlüğe 1 porsiyon ekle" → "1 porsiyon ekle" |
| recipe-1 | RecipeDetailView | 14 | 56 | 66 | 0 | 0 | "Günlüğe 1 porsiyon ekle" → "1 porsiyon ekle" |
| recipe-cooking | RecipeCookingView | 4 | 19 | 21 | 0 | 0 | – |
| recipes | RecipesView, RecipeCard | 8 | 54 | 58 | 1 | 1 | "Mutfak becerin, vaktin ve beslenme tarzınla ilgili üç kısa soruyu cevapla, sana uygun t…" → "Üç soru, sana uyan tarifler." |
| recipes-1 | RecipesView, RecipeCard | 8 | 57 | 63 | 0 | 0 | – |

### Analiz

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| analysis | AnalysisRootView, MuscleOverviewView, BodyOverviewSection, AnalysisStyle | 15 | 33 | 32 | 0 | 0 | "Rakamlarını görmek için haritada bir kasa dokun." → silindi |
| analysis-1 | AnalysisRootView, MuscleOverviewView, BodyOverviewSection, AnalysisStyle | 15 | 32 | 36 | 1 | 1 | "Görünen gelişimini zaman içinde izle" → silindi<br>"Gelişiminin seviyene göre beklenen hıza ne kadar uyduğunu gör" → silindi |
| analysis-2 | AnalysisRootView, MuscleOverviewView, BodyOverviewSection, AnalysisStyle | 15 | 40 | 45 | 1 | 1 | "Gelişimini doğru izlemek için istediğin sıklıkta fotoğraf çekmeye başla" → "Fotoğraf ekle" |
| analysis-add-measurement | AddMeasurementView | 3 | 21 | 22 | 0 | 0 | – |
| analysis-body | BodyOverviewSection | 7 | 55 | 57 | 1 | 1 | "Rakamlarını görmek için haritada bir kasa dokun." → silindi<br>"Görünen gelişimini zaman içinde izle" → silindi<br>"Gelişiminin seviyene göre beklenen hıza ne kadar uyduğunu gör" → silindi |
| analysis-goal | GoalViews | 11 | 46 | 51 | 1 | 0 | "Tahmini tek tekrar maksimumunla ölçülür; tek tekrarlık deneme yapman gerekmez." → "Tahmini 1TM ile ölçülür; maksimum denemen gerekmez." |
| analysis-insights | InsightViews | 6 | 70 | 84 | 3 | 3 | "Hareket önerilerini göster" → "Hareket öner"<br>"%@ hareketin diğerlerinin öngördüğünden güçlü. Diğerlerini yükseltmek gücünü dengeler." → "Fazladan setleri %@ dışındakilere ver."<br>"%@ hareketin diğer hareketlerinin önünde" → "%@ hareketin önde"<br>"1TM'in ayda %@ değişiyor; senin seviyende tipik olan %@ oranının önünde. Güzel gidiyor." → "1TM'in ayda %@ değişiyor; seviyende tipik olan %@."<br>"1TM'in ayda %@ değişiyor; senin seviyende tipik olan %@ oranının altında. Daha sık çalı…" → "1TM'in ayda %@ değişiyor; seviyende tipik olan %@. Daha çok set ya da dinlenme dene." |
| analysis-measurements | MeasurementsView | 3 | 48 | 51 | 1 | 1 | "Apple Sağlık'a eklediğin tartılar (akıllı tartıdan ya da başka bir uygulamadan) buraya…" → silindi |
| analysis-muscle | MuscleDetailView | 7 | 2 | 3 | 0 | 0 | – |
| analysis-progress | ProgressChartsView, DGLineChart | 6 | 44 | 18 | 1 | 1 | "Bu hareketin nereye gittiğini ve gelişimin nerede durduğunu gör." → "Bu hareketin nereye gittiğini gör." |
| analysis-progress-1 | ProgressChartsView, DGLineChart | 6 | 59 | 74 | 2 | 2 | "1TM'in ayda %@ değişiyor; senin seviyendeki sporcular genelde ayda yaklaşık %@ kazanır." → "1TM'in ayda %@. Seviyende tipik olan %@."<br>"Son antrenmanlarına dayanır. Güçlendikçe gelişim doğal olarak yavaşlar." → silindi<br>"Seviyene göre beklenenden hızlı gelişiyorsun" → "Beklenenden hızlı"<br>"Skor geçmişin antrenman yaptıkça oluşur." → "Antrenman yaptıkça oluşur."<br>"bu tarihe kadarki 7 günde set" → "7 günde set" |
| analysis-progress-2 | ProgressChartsView, DGLineChart | 6 | 40 | 43 | 0 | 0 | "bu tarihe kadarki 7 günde set" → "7 günde set" |
| analysis-score | ExerciseScoreView | 11 | 33 | 37 | 1 | 3 | "Genel ve Yarışmacı grupları Pro'dur." → "Genel ve Yarışmacı Pro'da."<br>"Her seviye için gereken" → "Seviyeler" |
| analysis-score-1 | ExerciseScoreView | 11 | 59 | 68 | 1 | 1 | "Bu hareket için en üst seviyedesin." → "En üst seviyedesin."<br>"Her seviye için gereken" → "Seviyeler"<br>"Cinsiyetine, yaşına ve kilona göre tahmini 1TM. Seninki şu anki gücün, en iyinden düşük…" → "Cinsiyetin, yaşın ve kilon için tahmini 1TM." |

### Koç

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| coach | CoachChatView, CoachMessageRow, MarkdownTextView, ProposalCardView | 20 | 39 | 50 | 2 | 1 | – |
| coach-attach | CoachChatView, CoachMessageRow, MarkdownTextView, ProposalCardView | 20 | 15 | 15 | 0 | 0 | – |
| coach-consent-1 | CoachConsentView | 9 | 123 | 146 | 6 | 4 | – |
| coach-declined | CoachConsentView | 9 | 27 | 36 | 1 | 1 | "Koç, antrenman verini yapay zekâ sağlayıcısıyla paylaşmak için iznine ihtiyaç duyar. İz…" → "Koç, antrenman verini yapay zekâ sağlayıcısıyla paylaşmak için iznini ister. İzin olmad…" |
| coach-empty | CoachChatView, CoachMessageRow, MarkdownTextView, ProposalCardView | 20 | 24 | 33 | 0 | 0 | – |
| coach-threads | CoachThreadsView | 2 | 13 | 17 | 0 | 0 | – |

### Profil

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| profile | ProfileRootView, ProfileSections | 11 | 38 | 48 | 1 | 1 | "Başkalarını takip et, takipçilerin antrenmanlarını görsün. Neyin paylaşılacağını sen se…" → "Sen seçmeden hiçbir şey paylaşılmaz."<br>"Birlikte antrenman yaptığın kişileri takip et" → "Salon arkadaşlarını takip et"<br>"Bugünkü hedefe %lld öğün kaydı kaldı." → "Bugünkü hedefe %lld öğün" |
| profile-1 | ProfileRootView, ProfileSections | 11 | 34 | 32 | 0 | 0 | – |
| profile-about | AboutView | 4 | 25 | 27 | 0 | 0 | – |
| profile-account | GuestAccountViews, AuthComponents | 8 | 32 | 36 | 1 | 1 | "Antrenmanların bu iPhone'da kalır. Hesabı sonra da açabilirsin." → "Her şey bu iPhone'da kalır. Hesabı sonra da açabilirsin." |
| profile-coach-settings | CoachSettingsSection | 1 | 38 | 38 | 1 | 1 | "Konuşma geçmişini sil" → "Konuşmaları sil"<br>"Koç yorumları, antrenman sonunda ve haftalık özette görünen kısa notlardır. Yapay zekâ…" → "Antrenman sonunda ve haftalık özette. Yapay zekâ veri paylaşımı gerekir." |
| profile-consents | ContributionPreviewView, SettingsView | 10 | 7 | 6 | 0 | 0 | – |
| profile-contribution | ContributionPreviewView, SettingsView | 10 | 48 | 52 | 2 | 2 | "Geçen ay ne paylaşıldı?" → "Geçen ay paylaşılan" |
| profile-delete | DeleteAccountView | 6 | 45 | 57 | 2 | 2 | – |
| profile-delete-2 | DeleteAccountView | 6 | 15 | 14 | 0 | 0 | – |
| profile-edit | ProfileEditView | 2 | 38 | 43 | 0 | 0 | – |
| profile-edit-1 | ProfileEditView | 2 | 36 | 34 | 0 | 0 | – |
| profile-how | HowItWorksView | 5 | 89 | 119 | 4 | 4 | "Güç Skorun, aynı cinsiyet, yaş ve kiloda ağırlık çalışanlar arasında nerede durduğunu g…" → "Cinsiyeti, yaşı ve kilosu seninle aynı ağırlık çalışanlar arasındaki yerin."<br>"Kaydettiğin her set, tek tekrarda kaldırabileceğin en yüksek ağırlığın tahminine çevril…" → "Her set, tahmini tek tekrar maksimumuna çevrilir. Az tekrarlı setlere daha çok güvenilir."<br>"Setlerinden 1TM tahminine" → "Setlerden 1TM'ye"<br>"Son antrenmanların daha çok sayılır; tahmin güçlendikçe de ara verince de sana ayak uyd…" → "Yakın tarihli antrenmanlar daha çok sayılır."<br>"Tahminin; cinsiyet, yaş ve kilona uyan kişilerin güç dağılımı üzerine yerleştirilir. So…" → "Cinsiyeti, yaşı ve kilosu seninle aynı kişilerle karşılaştırılır: 0–100 arası yüzdelik…"<br>"Benzer kişilerle karşılaştırma" → "Benzer kişiler" |
| profile-how-1 | HowItWorksView | 5 | 69 | 98 | 4 | 5 | "Güç sporlarında yarışan sporcular. En zorlu karşılaştırma." → "Güç sporlarında yarışanlar."<br>"Düzenli ağırlık çalışanlar. Varsayılan seçenektir ve çoğu kişi için en adil karşılaştır…" → "Düzenli ağırlık çalışanlar. Varsayılan grup."<br>"Referans grubu, skorunun karşılaştırıldığı kişilerin kümesidir. Aralarında geçiş yapabi…" → silindi<br>"Verinin büyük kısmı yarışan sporculardan gelir. Skoru sporcular yerine düzenli ağırlık…" → "Veri çoğunlukla yarışmacılardan gelir; düzenli ağırlık çalışanlara göre ayarlarız."<br>"Hareket skorları kas grubu skorlarında ve genel skorunda birleşir; daha emin olduğumuz…" → "Hareket skorları kas ve genel skorda birleşir. Emin olduklarımız daha çok sayılır." |
| profile-how-2 | HowItWorksView | 5 | 104 | 108 | 5 | 3 | "Yeterli sayıda yakın ve düzgün kaydedilmiş seti olan bir halter hareketi." → "Yeterli ve yakın tarihli seti olan halter hareketi."<br>"Skorun yanında ne kadar emin olduğumuzu görürsün." → silindi<br>"Az set, makine hareketi ya da elimizdeki veriyle yalnızca gevşek bağlı bir hareket." → "Az set, makine ya da dolaylı bir hareket."<br>"Bazı veriler eksik ya da eski; ya da hareket benzer bir hareketten tahmin ediliyor." → "Bazı veriler eski, eksik ya da tahmin."<br>"Antrenman yapmayanlar dahil herkes. Az veriye dayanır, bu yüzden en kaba olanıdır." → "Antrenman yapmayanlar dahil herkes."<br>"Yarışmacı grubu en güvenilir olandır, çünkü doğrudan ölçülmüş sonuçlara dayanır. Ağırlı…" → "Yarışmacı grubu ölçülmüş sonuçlara dayanır. Ağırlık çalışanlar daha az, genel nüfus en…" |
| profile-licenses | AboutView | 4 | 44 | 48 | 1 | 1 | "Bu bileşenler ve kendi bağımlılıkları lisansları altında kullanılır. Egzersiz verileri…" → silindi |
| profile-measurements | MeasurementsView | 3 | 48 | 49 | 1 | 1 | "Apple Sağlık'a eklediğin tartılar (akıllı tartıdan ya da başka bir uygulamadan) buraya…" → silindi |
| profile-milestone | RewardsViews, ProfileMilestonesView | 21 | 25 | 24 | 0 | 0 | – |
| profile-paywall | PaywallView, PaywallSections | 13 | 50 | 60 | 0 | 1 | "Pro ile daha akıllı antrenman yap" → "Daha akıllı antrenman"<br>"Antrenman kaydı ve güç skorların her zaman ücretsiz kalır." → "Kayıt ve skorlar hep ücretsiz." |
| profile-paywall-1 | PaywallView, PaywallSections | 13 | 69 | 77 | 0 | 0 | "Antrenman sonrası ve haftalık koç yorumları" → "Koç yorumları"<br>"Gelişim tahmini ve plato analizi" → "Tahmin ve plato analizi"<br>"Skorunu karşılaştırabileceğin gruplar" → "Karşılaştırma grubu"<br>"Yemeğinin fotoğrafından kalori" → "Fotoğraftan kalori"<br>"Sınırsız antrenman, program ve geçmiş" → "Sınırsız antrenman, program, geçmiş" |
| profile-paywall-coach | PaywallView, PaywallSections | 13 | 45 | 53 | 0 | 0 | "Koçunla konuşmaya devam et" → "Koçla konuşmaya devam"<br>"Antrenman kaydı ve güç skorların her zaman ücretsiz kalır." → "Kayıt ve skorlar hep ücretsiz." |
| profile-people | FindPeopleView | 2 | 26 | 28 | 1 | 1 | "Başkalarını takip et, takipçilerin antrenmanlarını görsün. Neyin paylaşılacağını sen se…" → "Sen seçmeden hiçbir şey paylaşılmaz." |
| profile-privacy | SettingsView | 7 | 47 | 55 | 2 | 2 | "Anonim kullanım istatistiklerini paylaş" → "Anonim kullanım istatistikleri" |
| profile-ranking | SocialRankingView | 8 | 54 | 64 | 2 | 2 | "Sıralamayı görmek için skorunu paylaşan kişileri takip et." → "Skorunu paylaşan kişileri takip et."<br>"Skorlar cinsiyet, yaş ve kiloya göre zaten normalleştirilmiştir; herkes eşit koşulda ya…" → "Cinsiyet, yaş ve kiloya göre ayarlı. Yalnızca skor ve antrenman sayısı görünür."<br>"Bu sıralamada görünmek için Gizlilik ve paylaşım'da “Güç Skoru ve haftalık sayı” seçene…" → "Burada görünmek için Gizlilik ve paylaşım'da “Güç Skoru ve haftalık sayı”yı aç." |
| profile-rewards | RewardsViews, ProfileMilestonesView | 21 | 54 | 59 | 0 | 0 | "Sonraki kademeye %lld XP" → "Sonraki kademe: %lld XP"<br>"Bugünkü hedefe %lld öğün kaydı kaldı." → "Bugünkü hedefe %lld öğün"<br>"Üçünü de bitirirsen kusursuz gün: +%lld XP." → "Üçü birden: +%lld XP" |
| profile-settings | SettingsView | 7 | 25 | 26 | 0 | 0 | – |
| profile-settings-1 | SettingsView | 7 | 29 | 28 | 0 | 0 | – |
| profile-sharing | SharingSettingsView, SocialProfileForm | 6 | 67 | 76 | 2 | 2 | "Başkalarını takip et, takipçilerin antrenmanlarını görsün. Neyin paylaşılacağını sen se…" → "Sen seçmeden hiçbir şey paylaşılmaz."<br>"Birlikte antrenman yaptığın kişileri takip et" → "Salon arkadaşlarını takip et"<br>"Şu anda hiçbir şey paylaşılmıyor. Profil oluşturduğunda da böyle gizli başlar; takipçil…" → "Şu an hiçbir şey paylaşılmıyor. Yeni profil gizli başlar." |
| profile-signout | SettingsView | 7 | 36 | 41 | 0 | 1 | – |
| profile-social-edit | SharingSettingsView, SocialProfileForm | 6 | 67 | 76 | 2 | 2 | "Başkalarını takip et, takipçilerin antrenmanlarını görsün. Neyin paylaşılacağını sen se…" → "Sen seçmeden hiçbir şey paylaşılmaz."<br>"Birlikte antrenman yaptığın kişileri takip et" → "Salon arkadaşlarını takip et"<br>"Şu anda hiçbir şey paylaşılmıyor. Profil oluşturduğunda da böyle gizli başlar; takipçil…" → "Şu an hiçbir şey paylaşılmıyor. Yeni profil gizli başlar." |
| profile-workout-settings | SettingsView | 7 | 50 | 57 | 1 | 1 | "Pazar özeti bildirimi" → "Pazar özeti"<br>"Antrenmanda ekranı açık tut" → "Ekranı açık tut"<br>"Antrenmanı kilit ekranında ve Dynamic Island'da göster" → "Kilit ekranı ve Dynamic Island"<br>"Her setten sonra dinlenme sayacını başlat" → "Set bitince dinlenme sayacı"<br>"Programında süre yazmayan hareketler için. Tek eklemli hareketlerde orantılı olarak kıs…" → "Programda süre yoksa. Tek eklemli hareketlerde kısalır." |

### Özet hikâyesi

| Ekran | Dosya | Stil | Kelime TR | Kelime EN | Uzun TR | Uzun EN | Gereksiz veya uzun metin |
|---|---|---|---|---|---|---|---|
| recap-month | RecapPages, RecapStoryView | 21 | 9 | 9 | 0 | 0 | "Kaydettiğin her şey, bir dakikada." → silindi |
| recap-year | RecapPages, RecapStoryView | 21 | 9 | 9 | 0 | 0 | "Kaydettiğin her şey, bir dakikada." → silindi |

**Toplam**: 139 ekran, TR 5481 kelime, EN 6140 kelime.

## Görüntüsü alınamayan yüzeyler

Metinleri katalogda gözden geçirildi, `DSFont` dönüşümü ve lint kuralı onları da kapsıyor, ama ekran görüntüsüyle ölçülmediler:

- Başka bir kişinin profili, takipçi listesi, şikâyet sayfası: sunucudaki sosyal profil gerekir.
- Yönetici ekranları (tarif ve ürün düzeltme): yalnızca yönetici hesabında açılır.
- Widget'lar ve Canlı Etkinlik: ana ekranda ve kilit ekranında çizilir.
- Hedef değişikliği sayfası ve yarım kalan antrenman uyarısı: deneme hesabında o durum oluşmuyor.

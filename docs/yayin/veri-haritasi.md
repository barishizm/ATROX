# Veri haritası

23 Aralık 2026, `claude/flows-rebuild`. Her veri: nerede sorulur → nereye yazılır → kim okur. "Sorun" sütunu çalışmadan önceki durumu, "Karar" bugünkü
durumu anlatır. "Kopuk" = soruluyor veya saklanıyordu ama hiçbir ekran ya da hesap kullanmıyordu. Hukuki dökümü `docs/VERI-ENVANTERI.md`'de.
"Test" sütunundaki adlar test dosyalarıdır; noktadan sonrası dosyadaki testin adıdır.

## 1. Kurulumda ve profilde sorulanlar

| Veri | Nerede sorulur | Nereye yazılır | Önce kim okuyordu | Sorun | Karar | Test |
|---|---|---|---|---|---|---|
| Ad | Kurulum, Profili düzenle | `profiles.first_name` | Profil başlığı, koç karşılaması | – | Kalır | `ProfileModelTests` |
| Soyad | Kurulum, Profili düzenle | `profiles.last_name` | Yalnızca profil başlığı | İlk ekranda ikinci bir alan, karşılığı yok | Kurulumdan çıkar, profil düzenlemede isteğe bağlı kalır | `ProfileModelTests` |
| Doğum tarihi | Kurulum, Profili düzenle, Sağlık | `profiles.birth_date` | Skor, kalori, koç, 16+ kapısı | – | Kalır | `OnboardingViewModelTests` |
| Cinsiyet | aynı | `profiles.sex` | Skor, kalori, koç, anatomi figürü | – | Kalır | `NutritionTests`, `HealthTests` |
| Birimler | Ayrı kurulum ekranı, Ayarlar | `user_settings.unit_system` | Bütün ağırlık ve uzunluklar | Telefonun bölgesi biliniyor, yine de tam ekran soru | Bölgeden gelir, boy/kilo ekranında tek dokunuşla değişir | `OnboardingViewModelTests.unitDefaultFollowsRegion`, `ProfileModelTests.unitSwitchUpdatesProfileAndSettingsTogether` |
| Boy | Kurulum, Profili düzenle, Sağlık | `profiles.height_cm` | Kalori, FFMI | Değişince kalori hedefi değişmiyor | Hedef kendiliğinden güncellenir | `NutritionPlanTests`, `EnergyPlanTests.aRealChangeMovesTheTargetAndSaysWhy` |
| Kilo | Kurulum, Ölçüm ekle, beslenme soruları, Sağlık | `body_measurements` | Skor, su hedefi, kalori (yalnızca hedef kurulurken) | Tartılınca kalori hedefi eskide kalıyor | aynı | `NutritionPlanTests.theTargetMovesWithTheWeightAndSaysWhy` |
| Deneyim | Kurulum, Profili düzenle | `profiles.experience` | Program önerisi, katkı, koç | – | Kalır | `ProgramTemplateTests`, `ContributionTests` |
| Amaç | Kurulum, Profili düzenle, koç önerisi | `profiles.goal` | Program önerisi, kalori, koç | Çoklu seçtirip yalnızca ilkini saklıyor: **kopuk** | Tek seçim: "asıl amacın" | `NutritionPlanTests.aNewGoalInTheProfileMovesTheDial`, `ProgramTemplateTests.strengthGoalFavorsTheFiveByFive` |
| Haftalık gün | Kurulum, Profili düzenle, koç önerisi | `profiles.weekly_frequency` | Program önerisi, haftalık hedef, kalori, koç | Sayı soruluyor, program kurulurken günler yeniden soruluyor | Kurulumda günlerin kendisi seçilir; sayı ondan çıkar | `OnboardingTrainingTests.trainingDaysGiveTheFrequency`, `AccountModelTests.theDaysDecideTheNumber` |
| Antrenman günleri (hangi gün) | Program kurulumu | cihaz: `routine.week.v1` | Hafta şeridi, sıradaki antrenman, widget | Program yoksa kaybolur | `profiles.training_days`; program kurulumu, hatırlatma ve hafta planı okur. Sunucu sütunu yazıldı, uygulanmadı (`BLOCKED.md` X16); o zamana kadar cihazda | `TemplateListModelTests.theProgramsLandOnTheWeekdaysAndKeepTheirOwnNames`, `TrainingReminderTests.theProfilesDaysCountUntilThereIsAProgram`, `ProfileUITests.testTrainingDaysAndFocusMusclesAreSaved` |
| Ekipman | Kurulum, Profili düzenle | `profiles.equipment_access` | Kütüphane süzgeci, şablon uyarlama, koç, ilk set | – | Kalır | `LibraryModelTests` |
| Kısıtlamalar | Kurulum, Profili düzenle | `profiles.limitations` | Şablon uyarlama, koç | – | Kalır, vücut üzerinde seçilir | `OnboardingTrainingTests` |
| Kısıtlama notu | aynı | `limitations` (`note:`) | Yalnızca koç | – | Kalır | aynı |
| Odak kaslar | Yalnızca ölü `PlanQuizView` | cihaz: `preSignup.answers` | **Kimse** | **Kopuk**; soru ekranına ulaşılamıyor bile | Canlı kuruluma taşınır; `profiles.focus_muscles`; program önerisi (ek set) okur, koç X18'den sonra okur. Kütüphane alfabetik kalır: yeri değişen liste aranan hareketi saklar | `TemplateListModelTests.focusMusclesOfTheProfileAddSets`, `ProgramTemplateTests.aFocusMuscleGetsMoreSetsInEveryTemplate`, `ProfileUITests.testTrainingDaysAndFocusMusclesAreSaved` |
| Kullanım koşulları + gizlilik | Kurulum | `consents` | Onay geçmişi, ispat | Sorulmadan önce profil sunucuya yazılıyor | Kişisel veri hesaba yazılmadan önce sorulur | `OnboardingViewModelTests.answersAreSavedWithTheConsentAndNotBefore`, `OnboardingConsentTests` |
| Model katkısı | Kurulum, Gizlilik | `consents` | `ContributionService` | – | Kalır, ön işaretsiz | `OnboardingConsentTests` |
| İlk set (ağırlık × tekrar) | Kurulum | `workouts` (`source = onboarding`) | Skor, geçmiş, sonraki hedefler | – | Kalır | `OnboardingLiftsTests` |

## 2. Beslenme

| Veri | Nerede sorulur | Nereye yazılır | Önce kim okuyordu | Sorun | Karar | Test |
|---|---|---|---|---|---|---|
| Hedef kilo | Beslenme soruları | `diary_logs` (`goal_weight`, `amount`) | **Kimse** | **Kopuk** | Tahmini bitiş, ilerleme çubuğu, hedefe varınca koruma kalorisi | `EnergyPlanTests.progressRunsFromStartToGoal`, `EnergyPlanTests.reachingTheGoalEndsTheDeficit`, `EnergyPlanTests.theForecastIsARange` |
| Tempo | Beslenme soruları | **Hiçbir yere** | Yalnızca o anki hesap | Hedef yeniden hesaplanınca kaybolur: **kopuk** | Aynı satırın `label` alanı (göç gerekmez) | `EnergyPlanTests.aRecordSurvivesTheDiary` |
| Başlangıç kilosu | – | – | – | İlerleme çizilemiyor | Aynı satırın `quantity` alanı | `EnergyPlanTests.progressRunsFromStartToGoal` |
| Günlük hareket | Beslenme soruları + hedef ekranı | `nutrition_targets.activity` | Hedef ekranı | Antrenman gününden tahmin edilip yeniden soruluyor, iki kez sayılıyor | Yalnızca antrenman dışı hareket sorulur; antrenman profilden ve kayıtlardan gelir | `NutritionPlanTests.onlyWhatTheAppCannotKnowIsAsked`, `EnergyPlanTests.theAnsweredMovementStays` |
| Kalori ve makro hedefi | Beslenme soruları, hedef ekranı | `nutrition_targets` | Halka, makrolar, öğün payı, tarifler, koç | "Otomatik" yazıyor ama hiç güncellenmiyor | Profil, tartı veya antrenman değişince yeniden hesaplanır, nedeni ekranda yazar | `NutritionPlanTests`, `EnergyPlanTests`, `NutritionUITests.testATargetIsWorkedOutFromTheProfileAndMovedWithTheDial` |
| Mutfak becerisi, süre, beslenme biçimi | Beslenme soruları | cihaz: `nutrition.preferences` | Tarif sıralaması | Kalori hedefi isteyene üç yemek sorusu | Hedeften ayrılır, Tarifler'de sorulur | `RecipeRecommenderTests` |
| Yemek kayıtları | Yemek ekle | `food_entries` | Günlük, seri, tekrar ekleme, koç (toplam) | – | Haftalık değerlendirme de okur | `EnergyCheckInTests`, `NutritionCheckInTests`, `LoggedFoodsTests` |
| Öğün fotoğrafı küçük resmi | Fotoğrafla ekle | cihaz (`FoodEntry.thumbnail`) | Öğün ayrıntısı, tekrar ekleme listesi | – | Kalır | `FoodCaptureTests` |
| Su | Su kartı | `diary_logs`, Sağlık | Su kartı, XP | – | Kalır | `WaterUnitTests` |
| Oruç | Oruç kartı | `diary_logs` | Oruç kartı | 18 yaş altına da öneriliyor | 18 yaş altında kapalı | `NutritionQuickTests.fastingIsNotOfferedUnder18` |
| Yakılan enerji | Sağlık izni | saklanmaz | "Yakılan" sayısı | Hedefle bağı açıklanmıyor | Sayıya dokununca hedefin bunu zaten içerdiği yazar | `HealthTests.burnedEnergyChangesAreReportedOnlyWhenConnected` |

## 3. Antrenman, ölçüm ve skor

| Veri | Nerede sorulur | Nereye yazılır | Kim okur | Sorun | Karar | Test |
|---|---|---|---|---|---|---|
| Program, gün, hareket, hedef set/tekrar/RIR/dinlenme | Program ekranları, koç | `routines*` | Bugün, canlı antrenman, widget, koç | – | Kalır | `RoutineEditorModelTests` |
| Set (ağırlık, tekrar, RIR, tür) | Canlı antrenman, geçmiş | `sets` | Skor, rekor, sonraki hedef, analiz, koç | – | Kalır | `ActiveWorkoutTests` |
| Antrenman süresi | Kendiliğinden | `workouts.started_at/ended_at` | Özet, geçmiş | Kaloriye bağı yok | Son dört haftanın gerçek antrenmanları hedefe girer | `EnergyPlanTests.thenTheLastFourWeeksCount`, `EnergyPlanTests.thePlanCountsUntilTheLogCoversFourWeeks` |
| His (yıldız) | Özet, ayrıntı | `workouts.rating` | Ayrıntı, uygulama değerlendirme isteği (`ReviewPrompt`) | – | Kalır | `ReviewPromptTests`, `WorkoutHistoryTests` |
| Antrenman ve hareket notu | Özet, canlı | `workouts.notes`, `workout_exercises.notes` | Ayrıntı, sonraki antrenman | – | Kalır | `WorkoutSessionTests` |
| Çevre ölçüleri | Ölçüm ekle | `body_measurements` | Ölçümler, Analiz | – | Kalır | `MeasurementRepositoryTests` |
| Yağ oranı | Ölçüm ekle | `body_measurements` | Analiz (FFMI) | – | Kalır | `BodyCompositionTests` |
| İlerleme fotoğrafı | Ölçüm ekle | cihaz | Ölçümler | – | Kalır | `ProfileModelTests` |
| Kaldırış hedefi | Hedefler | cihaz (`LiftGoalStore`) | Bugün, skor ekranı, özet kutlaması | – | Kalır | `LiftGoalTests` |

## 4. Hesap, sosyal, abonelik, ayarlar

| Veri | Nerede | Nereye | Kim okur | Test |
|---|---|---|---|---|
| E-posta, sağlayıcı | Hesap | Supabase Auth | Giriş, Ayarlar | `AuthFlowModelTests` |
| Kullanıcı adı, görünen ad, fotoğraf, görünürlük | Paylaşım ayarları | `social_profiles` | Profil, sıralama, takipçiler | `SocialModelTests` |
| Takip, engel, şikâyet | Profil sayfası | `follows`, `reports` | Listeler, ekip | `SocialModelTests` |
| Koç mesajları ve notları | Koç | `coach_*` | Koç | `CoachTests` |
| Abonelik | StoreKit | `entitlements` | Pro kapıları | `ProEntitlementTests` |
| Tema, dil, plak, dinlenme, RIR, ekran açık | Ayarlar | cihaz / `user_settings` | İlgili ekranlar | `DeviceSettingsTests`, `UnitsTests` |
| Haftalık özet günü/saati | Ayarlar | cihaz | Bildirim | `WeeklySummaryPresenterTests` |

## 5. İlk listede unutulanlar

| Veri | Nerede | Nereye | Kim okur | Sorun ve karar | Test |
|---|---|---|---|---|---|
| Profil dili (`locale`) | Kendiliğinden | `profiles.locale` | Koç ve haftalık özet (sunucu) | – | `AccountModelTests` |
| Favori hareketler | Kütüphane | cihaz | Kütüphane | – | `LibraryModelTests` |
| Özel hareketler | Kütüphane | `custom_exercises` | Kütüphane, antrenman, skor | – | `CustomExerciseTests` |
| Program (haftanın günleri) | Program kurulumu | cihaz (`RoutinePlanStore`) | Hafta şeridi, widget | – | `RoutineBuilderTests` |
| Sağlık bağlı bilgisi | Ölçümler, kurulum | cihaz | Tartı aktarımı, yakılan kalori | – | `HealthTests` |
| Koç belleği | Koç | `coach_memory` | Koç, Ayarlar | – | `CoachRepositoryTests` |
| `user_settings`: tema, RIR sütunu, dinlenme, bar, plakalar | Ayarlar | cihaz ve `user_settings` (`DeviceSettings`) | Canlı antrenman, görünüm; yeni telefonda ilk girişte | **Kopuktu**: varsayılan değerle yazılıyor, kimse okumuyordu. Artık alan alan birleşir | `DeviceSettingsTests` |
| `user_settings.reference_group` | Sorulmuyor, tek değeri var | `user_settings` | `ScoreService`, koçun sunucu sorgusu | Tek karşılaştırma grubu var, soru gereksiz | `ScoreServiceTests` |
| Hatırlatma (açık mı, saat) | Kurulumun program sayfası, Ayarlar | cihaz | `TrainingReminder` | Yeni; kapalı gelir | `TrainingReminderTests`, `ProfileUITests.testTheTrainingReminderIsOffUntilItIsWanted` |
| Kalori değerlendirmesinin kabulü | Haftalık değerlendirme | `diary_logs`, hedefin kendi kaydı | Hedef, bir sonraki değerlendirmenin günü | Yeni; yalnızca kullanıcı onaylayınca uygulanır. Hesaptan çıkarılan günler saklanmaz | `EnergyCheckInTests`, `NutritionCheckInTests` |
| Günlük notu, aktivite, adım | Artık sorulmuyor | `diary_logs` eski türler | Dışa aktarma | Yeni kayıt yok, eskiler korunur | `DiaryTests` |
| Onay kayıtları | Kurulum, Ayarlar | `consents` | Onay geçmişi, kapılar; misafirden hesaba sürüm ve zamanıyla geçer | – | `LocalAccountTransferTests`, `OnboardingConsentTests` |
| Kullanım istatistiği anahtarı | Ayarlar | cihaz | `AnalyticsService` | – | `AnalyticsAppTests` |

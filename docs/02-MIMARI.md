# 02 — Mimari

## 1. Genel görünüm

```
┌────────────────────────── iPhone ──────────────────────────┐
│  SwiftUI Features  (Auth, Onboarding, Library, Workout,     │
│                     Analysis, Coach, Social, Profile, Paywall)│
│        │                    │                    │           │
│   DesignSystem          DataKit              CoachKit        │
│                    (SwiftData + Sync)      (SSE istemcisi)   │
│                         │                                    │
│                    StrengthKit  ◄── model paketi (Core ML +  │
│                  (skor motoru)       params.json, imzalı)    │
│   HealthKit · ActivityKit · WidgetKit · StoreKit 2           │
└───────────────┬───────────────────────────┬─────────────────┘
                │ PostgREST (RLS)           │ SSE
┌───────────────▼───────────────────────────▼─────────────────┐
│ Supabase:  Postgres · Auth · Storage · Edge Functions        │
│   coach-chat ─► DeepSeek resmi API (deepseek-flash)          │
│   appstore-notifications · delete-account · contribute       │
└───────────────▲──────────────────────────────────────────────┘
                │ SQL dışa aktarma (anonim katkılar)
┌───────────────┴──────────────┐
│ ml/  Python eğitim hattı      │──► model paketi ──► Storage
└───────────────────────────────┘
```

## 2. iOS uygulaması

### 2.1 Modüller

| Paket | Sorumluluk | Bağımlılık |
|---|---|---|
| `StrengthKit` | 1RM tahmini, dağılım fonksiyonları, kalibrasyon, hareket oranları, birleştirme, gelişim analitiği, model paketi yükleme/doğrulama | Foundation, CoreML (koşullu) |
| `DataKit` | SwiftData modelleri, depolar (repository), senkronizasyon motoru, Supabase istemcisi; tarif modeli ve önerici (katalog uygulamayla gelen `recipes.v1.json`, `tools/recipes` ile üretilir) | supabase-swift |
| `DesignSystem` | Renk/tipografi/boşluk belirteçleri, ortak bileşenler, haptik | SwiftUI |
| `CoachKit` | SSE istemcisi, mesaj/araç olayı modelleri, akış durum makinesi | Foundation |

Uygulama hedefi yalnızca özellikleri birleştirir. `StrengthKit` içindeki saf hesaplar Linux'ta da derlenir
(Core ML kullanan dosyalar `#if canImport(CoreML)` arkasında), böylece CI'da hızlı test edilir.

### 2.2 Durum yönetimi

- Görünüm modelleri `@Observable` ve `@MainActor`.
- Depolar `actor` veya `@ModelActor`; görünümler doğrudan `ModelContext` ile yazmaz.
- Bağımlılıklar tek bir `AppContainer` üzerinden `Environment` ile verilir; testlerde sahte uygulamalar takılır.
- Gezinme: 5 sekme (Bugün · Antrenman · Analiz · Koç · Profil), sekme başına `NavigationStack` + tipli rota enum'ı.

### 2.3 Yerel veri modeli (SwiftData)

Tüm modellerde ortak alanlar: `id: UUID`, `createdAt`, `updatedAt`, `deletedAt?`, `syncState` (`synced`/`pending`/`failed`).

| Model | Önemli alanlar |
|---|---|
| `UserProfile` | firstName, lastName?, birthDate, sex (`male`/`female`/`unspecified`), heightCm, unitSystem, experience, goal, weeklyFrequency, equipmentAccess, limitations |
| `BodyMeasurement` | date, weightKg, bodyFatPct?, source (`manual`/`healthkit`) |
| `Exercise` | catalogId, names (TR/EN), aliases, equipment, mechanic, force, primaryMuscles, secondaryMuscles, movementPattern, scoringType, anchorLift, loadConvention, ratio, ratioConfidence, isCustom |
| `Routine` → `RoutineDay` → `RoutineExercise` | sıra, hedef set sayısı, tekrar aralığı, hedef RIR, süperset grubu, dinlenme süresi |
| `Workout` → `WorkoutExercise` → `SetEntry` | startedAt, endedAt, notlar; set: weightKg, reps, rpe?, rir?, setType (`warmup`/`working`/`drop`/`failure`), isCompleted |
| `PersonalRecord` | exerciseId, kind (`weight`/`reps`/`e1rm`/`volume`), value, setId, date |
| `ScoreSnapshot` | scope (`exercise`/`muscle`/`overall`), key, referenceGroup, score, z, confidence, modelVersion, date |
| `InsightRecord` | kind, subject, severity, priority, action, payload (JSON), isActive, detectedAt, lastShownAt?, dismissedAt? — kimlik (kullanıcı, kind, subject) özetidir; koçun `get_insights` aracı kaynağı |
| `CoachThread` / `CoachMessage` | sunucudaki konuşmanın yerel önbelleği |

Şema `VersionedSchema` + `SchemaMigrationPlan` ile sürümlenir (ilk günden).

### 2.4 Senkronizasyon (çevrimdışı öncelikli)

- **Doğruluk kaynağı cihazdır.** Her yazma önce SwiftData'ya gider ve kaydı `pending` işaretler.
- **Sıra:** her geçiş önce çeker, sonra gönderir (`DataKit/Sync/SyncEngine`).
- **Gönderme (push):** `pending` kayıtlar tablo bağımlılık sırasına göre parça parça `upsert` edilir. Sunucunun reddettiği parça satır satır denenir; yalnız bozuk satır `failed` olur (neden saklanır). Geçici hata geçişi durdurur, satırlar `pending` kalır.
- **Çekme (pull):** Tablo başına `(updated_at, id) > imleç` keyset sayfalama; imleç sunucunun `updated_at` metnidir.
- **Çakışma:** Kayıt bazında son-yazan-kazanır (`updated_at`); yerel saat, `server_time()` ile ölçülen farkla sunucu saatine çevrilerek karşılaştırılır. Mezar taşı düzenlemeyi yener. Aktif antrenman ağacı cihazda kilitlidir: bitene kadar gönderilmez ve çekme onu ezmez.
- **Silme:** Yumuşak silme (`deleted_at`). 90 günden eski mezar taşları sunucuda zamanlanmış işle temizlenir.
- **Geri alma:** Cihaz, kendi gönderdiği son 500 silmeyi hatırlar; "Geri al" yalnızca bu silmeleri yener, başka cihazda yapılan silme yine kazanır.
- **Tetikleyiciler:** uygulama öne gelince, antrenman bitince, ağ geri gelince, 15 dakikada bir; üstel geri çekilme.
- **İlk giriş:** Tüm veriyi sayfalı çeker; ilerleme çubuğu gösterir. Başka hesabın yerel verisi varsa önce silinir; çıkışta yerel veri silinir.
- **Tek geçiş:** `SyncCoordinator` aynı anda bir geçiş çalıştırır; yerel yazmalardan birkaç saniye sonra (debounce) ve `BGAppRefreshTask` ile de tetiklenir.

Bu bölüm bilinçli olarak basit tutuldu: tek kullanıcı kendi verisini düzenler, eşzamanlı çok cihaz düzenlemesi nadirdir.

## 3. Backend (Supabase)

### 3.1 Tablolar

**Kullanıcı verisi (RLS: `user_id = auth.uid()`)**

`profiles` · `user_settings` · `consents` (tür, sürüm, verildi/geri alındı, zaman) · `body_measurements` (kilo, yağ
oranı ve 13 isteğe bağlı çevre ölçüsü `*_cm`, schema_35; ilerleme fotoğrafları sunucuya gitmez, yalnızca cihazda) ·
`custom_exercises` · `routines` · `routine_days` · `routine_exercises` · `workouts` · `workout_exercises` · `sets` ·
`personal_records` · `score_snapshots` · `insights` · `coach_threads` · `coach_messages` · `coach_memory` · `coach_usage` ·
`entitlements` (yalnızca servis rolü yazar; işlem+ortam başına bir satır, Pro kuralı `entitlement_tier()`)

**Herkese açık okuma**

`exercises` · `exercise_translations` · `catalog_versions` · `model_versions`

**Sosyal**

`public_profiles` (kullanıcı adı, görünen ad, avatar, gizli/açık hesap, paylaşım düzeyleri) · `follows` (istek/kabul; engel kayıtları ayrı) ·
`friendships` (eski istemciler için gölge; tetikleyici `follows`'a yansıtır) · `reports` · `security definer` fonksiyonlar.
Başkasının antrenman/program/rekor/kilo verisi tablolardan okunmaz: `profile_view(hedef)` sunucuda sahibin paylaşım düzeylerini ve
takip durumunu uygular, bölümleri `visible|locked|hidden` olarak döndürür; sahip tabloları yalnızca sahibine açık kalır (RLS değişmedi).
`public_profiles` tablosu da yalnızca sahibine okunur (schema_36); başkalarının profili yalnızca RPC'lerden gelir. Antrenman sayıları
(profil istatistikleri, haftalık sıralama) etkinlik paylaşımına bağlıdır. Engellenen taraf engeli öğrenmez: takip/istek
denemesi "profil yok" ile aynı yanıtı alır. İlişki yardımcıları (`social_is_blocked`, `social_are_friends`, `social_follows`)
istemciye kapalıdır. Paylaşılan haftalık sayı pazartesi 00:00 UTC'de başlar; kurulumda söylenen setler (`source = 'onboarding'`)
antrenman sayılmaz (schema_38, dağıtılmadı: BLOCKED X11). Uygulamada da her bölgede hafta pazartesi başlar
(`WeekPeriod`). Setlerdeki ağırlık gram hassasiyetindedir (`numeric(7,3)`, aynı göç); böylece lb ağırlıklar yazıldığı gibi döner. Avatar okuma politikası `private.avatar_visible()` (API'ye açık olmayan `private` şeması) üzerinden çalışır.

**Anonim (kullanıcı kimliği YOK)**

`ml_contributions` — bkz. §3.3

Ortak sütunlar: `id uuid`, `user_id uuid`, `created_at`, `updated_at` (tetikleyici ile), `deleted_at`.
Senkronize edilen her tabloda `(user_id, updated_at)` indeksi bulunur.

### 3.2 Edge Functions

| Fonksiyon | Görev |
|---|---|
| `coach-chat` | Kimlik doğrula → kota/yetki → bağlam kur → LLM ajan döngüsü → SSE akışı → kullanım kaydı. Konuşma kimliğini istemci verir; yarıda kesilen cevabın maliyeti tahmin edilir (fotoğraf 1.500 token) |
| `appstore-notifications` | App Store Server Notifications V2 imzasını Apple kök zinciriyle doğrula → `entitlements` güncelle (bildirim UUID'siyle idempotent; JWT'siz, `verify_jwt = false`) |
| `verify-purchase` | İstemciden gelen imzalı işlemi doğrula (ilk satın almada anında yetki) |
| `delete-account` | Kullanıcının tüm verisini ve Auth kaydını sil; Apple token'ını iptal et |
| `export-data` | Kullanıcının verisini JSON olarak üret |
| `contribute` | Anonim katkıyı doğrula ve kimliksiz yaz |
| `publish-score` | Sıralama skorunu makullük kontrolünden geçirip yaz |

### 3.3 Anonim katkı tasarımı

Cihaz, katkıya izin veren kullanıcı için ayda bir kez **özet** üretir ve `contribute` fonksiyonuna gönderir:

```
{ contribution_key,        // cihazda üretilen rastgele anahtar; user_id ile eşlenmez, 12 ayda bir değişir
  sex, age_band (5 yıllık), bodyweight_kg (tam sayıya yuvarlı), height_band (5 cm),
  experience_band, frequency_band,
  month (YYYY-MM),
  lifts: [{ exercise_id, best_e1rm_kg, best_set_reps, sessions_in_month }] }
```

- Fonksiyon JWT'yi yalnızca kötüye kullanım sınırlaması için kullanır; `user_id` tabloya yazılmaz, loglanmaz.
- Eğitim dışa aktarımında bir hücrede (cinsiyet × yaş bandı × kilo bandı × hareket) 20'den az katkı varsa o hücre dışarı verilmez.
- Kullanıcı izni geri alırsa cihaz `contribution_key` ile silme isteği gönderir.

### 3.4 Güvenlik

- Admin içeriği (`recipes`, `curated_foods`, `recipe-photos`): okuma giriş yapmış herkese, yazma yalnızca `is_admin()` (tablo `admin_users`, yalnızca SQL ile doldurulur); ayrıntı `docs/ADMIN.md`.
- Her tabloda RLS açık; politika yoksa erişim yoktur. Her politikanın pgTAP testi vardır.
- Servis rolü anahtarı yalnızca Edge Function ortamında.
- Edge Function'lar girdi şemasını doğrular (Zod), kullanıcı başına hız sınırı uygular.
- Model paketleri Ed25519 ile imzalanır; açık anahtar uygulamaya gömülüdür. İmza tutmazsa paket reddedilir ve gömülü model kullanılır.
- LLM'e giden veride ad, soyad, e-posta, kullanıcı kimliği bulunmaz.
- HealthKit verisi (boy, kilo, doğum tarihi, cinsiyet, Sağlık'taki kilo geçmişi) cihazda kalır: ham haliyle ne LLM'e (AI Koç bağlamı) ne de anonim katkıya (`contribute`) gider. Yalnızca kullanıcının onayıyla profile/ölçümlere kopyalanan değerler (kaynak = `healthkit`; kullanıcı Sağlık'ı bir kez bağladıktan sonra yeni tartılar `HealthAutoImporter` ile kendiliğinden — gözlemci sorgusu + arka plan teslimi + ön plana gelişte yakalama — kopyalanır, elle eşitleme düğmesi yoktur) o akışların normal kurallarına tabidir (LLM'de bantlama/yuvarlama, katkıda `bodyweight_kg` tam sayı ve `age_band`/`height_band`).
- İsteğe bağlı sertleştirme (P102): App Attest ile yalnızca gerçek uygulamadan gelen isteklerin kabulü.
- Veritabanı denetimi (2026-12-16, Supabase güvenlik denetleyicisi + elle inceleme, schema_36). Bilerek kabul edilen uyarılar:
  `authenticated_security_definer_function_executable` (27 adet) uygulamanın kendi RPC'leridir; hepsi `auth.uid()` ile kapsanır,
  `search_path = ''` sabittir, `anon` çalıştıramaz. schema_37 ile 27'den 20'ye indi: eski arkadaşlık RPC'leri (`send_request`,
  `respond_request`, `remove_friend`, `search_users`, `resolve_invite`, `friends_leaderboard`, `upsert_my_profile`) istemciye
  kapatıldı (fonksiyonlar duruyor, gerekirse tek `grant` ile geri açılır); engeller hâlâ `friendships` tablosunda olduğu için
  `block_user` / `unblock_user` / `list_social` açık. `coach_limits` yalnızca giriş yapmış kullanıcıya okunur (`anon` kapalı).
  Kalan 20 uyarı ancak her gövdeyi `private` şemasına taşıyıp `public`'te `security invoker` sarmalayıcı bırakarak susar; bu
  erişimi değiştirmez (uygulama yine çağırır), yalnızca denetleyiciyi susturur. Sızdırılmış parola koruması (HaveIBeenPwned) SQL değil, Auth ayarıdır ve panelden
  açılır (Authentication › Providers › Email; ücretli plan gerektirebilir). `supabase config push` kullanılmaz: `config.toml`
  sağlayıcı yer tutucuları uzak projede girişleri kapatır.

## 4. Ortamlar

| Ortam | Supabase | Uygulama yapılandırması | Amaç |
|---|---|---|---|
| Yerel | `supabase start` | Debug | Geliştirme ve testler |
| Staging | ayrı proje | Staging (TestFlight iç) | Gerçek cihaz testi, sandbox satın alma |
| Prod | ayrı proje | Release | Yayın |

Yapılandırma `.xcconfig` dosyalarından gelir; yalnızca `anon` anahtarı ve proje URL'si uygulamaya girer.

## 5. Gözlemlenebilirlik

- Uygulama: `OSLog` kategorileri, MetricKit, TelemetryDeck (kimliksiz olaylar).
- Sunucu: Edge Function logları, `coach_usage` tablosu (token, maliyet, sağlayıcı, gecikme), Supabase danışman raporları.
- ML: `model_versions` tablosunda her sürümün değerlendirme metrikleri ve model kartı bağlantısı.

## 6. Test stratejisi

| Katman | Araç | Kapsam |
|---|---|---|
| Skor motoru | Swift Testing | Altın vektör eşliği, sınır durumları, monotonluk özellik testleri |
| Veri/senkron | Swift Testing + sahte sunucu | Çakışma, çevrimdışı kuyruk, mezar taşları, geçişler |
| Arayüz | XCUITest | Giriş, onboarding, antrenman kaydı, satın alma (StoreKit test) |
| Veritabanı | pgTAP | RLS: sahip okur/yazar, yabancı okuyamaz |
| Edge Functions | `deno test` | Şema doğrulama, kota, sahte LLM ile ajan döngüsü |
| ML | pytest | Veri sözleşmeleri, metrik fonksiyonları, dışa aktarım eşliği |
| Koç kalitesi | Değerlendirme seti | Senaryo bazlı puanlama, güvenlik reddi, araç doğruluğu |

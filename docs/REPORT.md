# ATROX autopilot raporu

Başlangıç: 22 Aralık 2026 02:20. Dal: `autopilot` (push edilmedi). Son güncelleme: 22 Aralık 04:10. **Kullanım sınırı nedeniyle 1 saat 50 dakikada durdu; 24 saatlik hedef tamamlanmadı.**

## Kısa özet

Uygulama zaten olgundu; bu çalışma onu baştan kurmuyor, zayıf yerlerini bulup düzeltiyor. İlk saatte üç veri kaybı/erişim
sorunu, set kaydının akışı, hareket araması ve yanlış bir "takıldın" uyarısı düzeltildi. Hesapsız kullanım ve Strong/Hevy'den
geçmiş aktarma eklendi. Sırada açık görünüm, büyük yazı ve farklı telefon boyutları turu var.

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
| 8 | Hesapsız kullanım | Kayıt ekranında "Hesapsız devam et" var. Sonradan hesap açınca her şey hesaba taşınıyor. Apple'ın 5.1.1(v) kuralı bunu istiyor. | Yarım kalan giriş dahil 6 senaryo testi + ekran görüntüsü |
| 9 | İkinci anket kalktı | Kayıttan sonra tam ekran beslenme anketi açılmıyor; "Günlük hedef belirle"ye basınca geliyor. | Test + ekran görüntüsü |
| 10 | Düz arama ve sayfalar | Arama alanı listenin üstünde yüzmüyor; küçültülmüş antrenman çubuğu dinlenme süresini ve sıradaki hareketi gösteriyor; 31,25 kg artık 31,2 görünmüyor. | Ekran görüntüsü |
| 11 | Strong ve Hevy'den aktarma | Dosyayı seç (ya da paylaş menüsünden ATROX'a gönder), emin olunmayan hareketlere bak, ekle. Rekorlar, Güç Skoru ve skorun geçmişi hepsinden hesaplanıyor. İkinci kez eklemiyor, tek dokunuşla geri alınıyor. | 26 test + ekran görüntüsü. Gerçek bir Strong/Hevy dosyasıyla denenmedi; biçimler yayımlanmış örneklerden |
| 12 | Antrenmanları dışa aktarma | Ayarlar'da CSV; diğer uygulamalar ve ATROX'un kendisi okuyabiliyor. | Gidiş-dönüş testi |
| 13 | Seviyeler kilo olarak | Hareket skoru sayfasındaki okunmayan grafik yerine her seviyenin kaç kilo istediği ve senin yerin. | Test. Simülatörde henüz görülmedi |
| 14 | Değerlendirme isteği ve abonelik satırı | İyi geçen bir antrenmandan sonra (en az 8 antrenman) App Store puanı istenir; Ayarlar'da abonelik satırı var. | Kural testli; ikisi de simülatörde görülmedi |

**Açık sorun:** UI testlerinin son koşusu 14 testten sonra durduruldu ve 5'i başarısızdı (3 koç onayı, 2 erişilebilirlik). Koç
için bir düzeltme yazıldı ama yeniden koşulmadı. Bu çalışmadan önceki UI sonucu alınmadığı için eski mi yeni mi bilinmiyor.

Bağımsız bir inceleyici ilk yedi işi okudu ve 10 hata buldu (ikisi benim eklediğim). Dokuzu testleriyle düzeltildi; biri
(eski ortak favori listesinin hangi hesaba ait olduğu bilinemiyor) yalnızca eski TestFlight kullanıcılarını etkiliyor.

## Alanların durumu

| Alan | Durum | Not |
|---|---|---|
| Arayüz | Kısmen | Tasarım sistemi var. Açık görünüm, küçük/büyük telefon ve büyük yazı turu yapılacak |
| Hareket ve titreşim | Kısmen | Mevcut; Hareketi Azalt destekli. Cihazda bakılacaklar aşağıda |
| Sunucu | Var | Supabase; bu çalışmada uzak sunucuya hiçbir şey yazılmadı |
| Abonelik | Var | StoreKit 2 ve yerel yapılandırma çalışıyor; ödeme ekranı Apple'ın istediklerini gösteriyor |
| Erişilebilirlik | Kısmen | Otomatik denetim testleri var; elle VoiceOver turu yapılmadı |
| Diller | Var | Türkçe ve İngilizce, eksik metin yok |
| Performans | Kısmen | Açılış düzeltildi; ölçüm turu yapılacak |
| Gizlilik bildirimi | Var | Denetim betiği geçiyor |
| App Store metni ve gizlilik politikası | Kısmen | Mağaza metni `docs/APP-STORE-LISTING.md`; gizlilik politikası taslağı düzeltildi, yayınlanmadı |

## Sayılar

Derleme başarılı. Testler: uygulama 532, DataKit 590, StrengthKit 96, DesignSystem 42, CoachKit 85; hepsi geçiyor. Lint temiz. UI testleri: yukarıdaki açık soruna bak.

## Gerçek cihazda bakman gerekenler

- Tuş takımında ✓ basınca titreşim ve dinlenme çubuğunun gelişi.
- Süpersette sıradaki sete kayma ve "geri al" çubuğu.
- Kilit ekranındaki etkinlik: süpersette eşin adını göstermeli.

## Senden beklenenler

Elinde gerçek bir Strong veya Hevy dışa aktarma dosyası varsa Ayarlar › Antrenmanları içe aktar ile dene.

`docs/BLOCKED.md`: **yayındaki gizlilik politikası kamera ve mikrofon kullanılmadığını söylüyor, bu yanlış**; staging sunucusu katalog isteğine 404 dönüyor; koç onay ekranında DeepSeek adının ilk ekranda geçip geçmeyeceği.

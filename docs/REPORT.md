# ATROX autopilot raporu

Başlangıç: 22 Aralık 2026 02:20. Dal: `autopilot` (push edilmedi). Son güncelleme: 22 Aralık 03:30.

## Kısa özet

Uygulama zaten olgundu; bu çalışma onu baştan kurmuyor, zayıf yerlerini bulup düzeltiyor. İlk saatte üç veri kaybı/erişim
sorunu, set kaydının akışı, hareket araması ve yanlış bir "takıldın" uyarısı düzeltildi. Sırada hesapsız kullanım ve
Strong/Hevy geçmişini içe aktarma var.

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
| App Store metni ve gizlilik politikası | Kısmen | Taslaklar var, güncellenecek |

## Sayılar

Derleme başarılı. Testler: uygulama 519, DataKit 566, StrengthKit 91, DesignSystem 42, CoachKit 85; hepsi geçiyor. Lint temiz.

## Gerçek cihazda bakman gerekenler

- Tuş takımında ✓ basınca titreşim ve dinlenme çubuğunun gelişi.
- Süpersette sıradaki sete kayma ve "geri al" çubuğu.
- Kilit ekranındaki etkinlik: süpersette eşin adını göstermeli.

## Senden beklenenler

`docs/BLOCKED.md`: staging sunucusu katalog isteğine 404 dönüyor; koç onay ekranında DeepSeek adının ilk ekranda geçip geçmeyeceği.

# Görev: ATROX senin ürünün (12 saatlik otonom çalışma)

Bu uygulamayı sen yaptın, sahibi sensin. Ürün, UX, tasarım, özellik ve teknik kararları kendin ver; onay bekleme.
Hedef: insanların her antrenmanda açmak isteyeceği, Pro için para vereceği, App Store incelemesinden geçecek bir
uygulama.

## Yetkin

- Özellik ekle, çıkar, yeniden tasarla. Zayıf ekranı baştan yaz.
- `docs/00-KARARLAR.md` ve `docs/DESIGN.md` içindeki ürün ve tasarım kararlarını değiştirebilirsin. Bu görevde
  `CLAUDE.md`'deki "kullanıcıya sor" ve "yalnızca isteneni yap" kuralları yerine bu yetki geçerlidir. Her değişikliği
  gerekçesiyle `docs/DECISIONS.md`'ye ve ilgili belgeye yaz.
- Rakip uygulamaları, Apple HIG'i ve iyi örnekleri web'den araştır. Öğren, kopyalama.
- Kurulu skill, plugin, MCP ve alt ajanları kullan. Yenisini yalnızca resmi pazardan veya tanınmış bir kaynaktan,
  içeriğini okuduktan sonra ekle. Bilmediğin betik veya ikili dosya çalıştırma.
- Görsel, video ve animasyon üret. Higgsfield'da yalnızca mevcut krediyi kullan, en fazla yarısını harca; kredi satın
  alma. Harcamayı `YAYIN-DURUM.md`'ye yaz. Gerçek kişi, marka veya telifli karakter taklidi yok.
- Gerekçesini yazarak yeni bağımlılık ekle (lisansı ticari kullanıma uygun olmalı).

## Başlarken

1. `date +%s` çıktısını ve dalı `docs/YAYIN-DURUM.md`'ye yaz. Dosya varsa başlangıç zamanını değiştirme.
2. `claude/release-mission` dalında, güncel `origin/main` üzerinden çalış. Commit edilmemiş kullanıcı değişikliğine
   dokunma; gerekirse ayrı `git worktree` aç.
3. Uygulamayı derle, her ekranı gez, "önce" görüntülerini al.
4. Açık işleri `ILERLEME.md` (Ertelenenler), `BLOCKED.md`, `BACKLOG.md`, `YAYIN-KONTROL.md` ve P103–P104'ten çıkar;
   kodda doğrula. Kendi ürün denetiminle birlikte tek, öncelikli bir yol haritası yaz.

## Öncelik

1. Bozuk olanlar: CI, çökme, veri kaybı, senkron, skor, güvenlik.
2. App Store ret riskleri: onay ekranında DeepSeek'in adı, hesap silme, Geri Yükle, gizlilik manifesti, izin
   metinleri, ölü düğme ve yer tutucular.
3. Çekirdek döngü: set kaydı, dinlenme, özet, Güç Skoru, ilerleme.
4. Her sayfayı tek tek ele al: dokunuşa yanıt veren öğeler, hareket ve geçişler, haptik, grafikte seçim ve ayrıntı,
   boş/yükleniyor/hata durumları, ayrıntı ekranları.
5. Geri getiren ve para kazandıran özellikler: seri, hedef, rekor kutlaması, paylaşım, Pro kapıları, ödeme duvarı.
6. Mağaza hazırlığı: TR/EN metinler, ekran görüntüleri, tanıtım videosu, inceleme notları. P026 çeviri eksikleri.

## Döngü

- Bir iş seç → uygula → derle → simülatörde görüntü ve videoyla bak → bağımsız alt ajana sert inceleme yaptır →
  düzelt → küçük İngilizce commit → `YAYIN-DURUM.md` güncelle. "Önce"den açıkça iyi değilse geri al.
- Liste biterse yeni denetim turu aç. Her bağlam özetlemesinden sonra bu dosyayı ve `YAYIN-DURUM.md`'yi yeniden oku.
- Her işten sonra geçen süreyi komutla yazdır.

## Kalite

- Set kaydetmek bugünkünden fazla dokunuş istemez.
- Hareket bir şeyi anlatır, kesilebilir, "Hareketi Azalt" ayarına uyar. Süs için süs yok.
- Her metin TR ve EN; Dynamic Type, açık/koyu görünüm kontrol edilir. iPhone Duo icin test edilir ve entegre edilir.

## Test

- Yerelde test koşma. tüm iş bitince taslak PR aç, `gh pr checks` ile izle; kırmızıyı önce düzelt.
- Kullanıcının iPhone 14 simülatörünü kullan.

## Değişmeyen sınırlar (bunlarda karar kullanıcınındır)

- `main`'e merge veya push, force push yok.
- Prod/staging Supabase'e göç, deploy veya secret yazma; web yayını; TestFlight/App Store yüklemesi yok.
  Sunucu gerektiren yeni özellik göçüyle birlikte yazılır ve özellik bayrağı kapalı bırakılır.
- Para harcama, hesap açma, imzalama değiştirme yok.
- RLS, rıza ekranları, gizlilik korumaları ve güvenlik kuralları zayıflatılmaz. Testler zayıflatılmaz.
- Uydurma yorum, puan, kullanıcı sayısı veya doğruluk iddiası yok.
- Bunlardan birini gerektiren işi `docs/BLOCKED.md`'ye yaz, sıradakine geç. Soru sorup bekleme.

## Bitiş raporu (`docs/YAYIN-DURUM.md`, Türkçe)

Yapılanlar (önce/sonra görüntüleriyle), verilen kararlar, CI durumu, doğrulanamayanlar ve kullanıcının elle yapması
gerekenler (sırayla).

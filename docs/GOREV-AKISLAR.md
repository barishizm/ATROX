# Görev: Uygulamadaki bütün akışları elden geçir ve eksik olanları ekle

Ürünün sahibi sensin: akış, ekran, soru ve tasarım kararlarını kendin ver, onay bekleme. Bu görevde `CLAUDE.md`'deki
"kullanıcıya sor" ve "yalnızca isteneni yap" kuralları yerine bu yetki geçerlidir. `docs/GOREV-YAYIN.md`'deki yetki,
kalite, test ve "Değişmeyen sınırlar" bölümleri aynen geçerli.

Dal: `origin/claude/release-mission` henüz `main`'de değilse onun üzerinden, değilse `origin/main` üzerinden
`claude/flows-rebuild` aç ve taslak PR aç.

## 1. Önce envanter

Kod yazmadan:
- `docs/yayin/akislar.md`: uygulamadaki her akış (giriş noktası, adımlar, dokunuş sayısı, çıkışlar, hata ve boş
  durumlar, sorunlar) ve olması gerekip olmayan akışlar. Her ekranı simülatörde gez; yalnızca koda bakma.
- `docs/yayin/veri-haritasi.md`: toplanan her veri nerede soruluyor, nereye yazılıyor, **kim okuyor**.
- Rakip uygulamaları araştır, akışları önem sırasına diz.

## 2. Sıra

1. **Kayıt, giriş, ilk kurulum: sıfırdan.** Karşılama, `PlanQuizView`, hesap, doğrulama, şifre sıfırlama, misafir →
   hesap, `OnboardingFlowView`, rızalar, ilk Güç Skoru. Bilinen kopukluk: `focusMuscles` soruluyor, kimse okumuyor.
2. **Kalori ve beslenme:** hedef kurma, yemek ekleme (arama, hızlı ekleme, barkod, fotoğraf, ses/metin), düzeltme,
   geri alma, su, oruç, tarifler. Hedef, profildeki kilo, boy, yaş ve amaçtan gerekçesiyle hesaplansın; bunlar
   değişince güncellensin. Antrenmanla bağı kurulsun.
3. **Antrenman:** program oluşturma, başlatma, canlı kayıt, bitirme, özet, geçmiş, düzeltme.
4. **Skor ve analiz, koç, sosyal, abonelik, profil/ayarlar, hesap silme, bildirimler, widget'lar.**
5. **Eksik akışlar:** envanterde bulduklarını ekle. Yeni akış yalnızca gerçek bir kullanıcı ihtiyacını çözüyorsa
   eklenir; gerekçesini yaz. Gereksiz olanı birleştir veya çıkar.

## Her akış için

- Canlı ve etkileşimli: dokunulan, sürüklenen görsel öğeler, anlamlı geçiş ve haptik. Animasyon işi yavaşlatmaz.
- Girilen veri uygulamanın ilgili her yerine yansır. Aynı şey iki kez sorulmaz.
- Geri dönülebilir, yarıda kalırsa kaldığı yerden sürer, çevrimdışı ve hata durumunda veri kaybolmaz.
- Set kaydı ve sık yapılan işler bugünkünden fazla dokunuş istemez.
- Mevcut kullanıcı verisi korunur; yerel şema değişirse göç testi yazılır. Sunucuda yeni alan gerekirse göçü yaz,
  uygulama göçsüz de çalışsın, `BLOCKED.md`'ye not düş.

## Sağlık güvenliği (kalori ve kilo)

Kullanıcılar 16 yaşından büyük. 18 yaş altına kilo verme açığı önerme. Aşırı düşük kalori veya hızlı kilo kaybı
hedefine izin verme; güvenli alt sınırı güvenilir bir kaynağa dayandır ve belgeye yaz. Utandıran dil ve ceza mekaniği
yok. Hesaplar tahmindir, tıbbi tavsiye değildir; bunu ekranda sade dille söyle.

## Korunacaklar

Apple + Google + e-posta girişi, ön işaretli olmayan rıza kutuları, hesap silme, TR/EN, "Hareketi Azalt" ve VoiceOver.

## Döngü ve bitiş

Bir akışı bitir (kod, UI testi, görüntü ve video, bağımsız alt ajan incelemesi, commit, push, CI yeşil), sonra
sıradakine geç. İlerlemeyi `akislar.md`'de işaretle.

Bitiş koşulu:
- `akislar.md`'deki her akış tamamlanmış veya gerekçesiyle `BLOCKED.md`'de.
- Veri haritasındaki her alanın bir okuyanı ve testi var.
- PR'daki bütün CI kontrolleri yeşil (`gh api` ile gösterildi).
- Türkçe rapor: akış akış ne değişti (önce/sonra), gerçek sunucu ve cihazda elle denenmesi gerekenler.

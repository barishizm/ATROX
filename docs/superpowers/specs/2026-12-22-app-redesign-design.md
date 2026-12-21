# Uygulama yenilemesi: tek dünya, düz yüzeyler, okunur antrenman (2026-12-22)

**İstek:** Uygulamayı baştan sona simülatörde incele; premium, modern-minimal bir takip/analiz uygulaması olarak
yeniden tasarla; "AI slop" olmasın. Tasarım kararları bu belgede gerekçesiyle yazılıdır, kullanıcı ayrı onay vermedi.

## İncelemede bulunanlar

1. Beş sekme beş ayrı dünya: yeşil parıltı, mavi parıltı + cam, düz siyah, el yazısı selam, degrade + maskot.
   Karar 16b (Liquid Glass'tan çıkış) yarım kalmış: ~45 yerde hâlâ cam var.
2. Canlı antrenmanda "önceki" sütununa 13 pt kalıyor; `62,5 × 8` harf harf alt alta dizilip satırı iki katına çıkarıyor.
3. Tuş takımı düzenlenen satırı örtüyor; hedef önerisi kesiliyor.
4. Program varken plan yoksa Bugün "Dinlenme günü" diyor ve çıkış vermiyor.
5. Bugün ve gün sayfası ne yapılacağını söylüyor (3 × 5–8) ama **kaç kiloyla** olduğunu söylemiyor.
6. Canlı antrenmana (dinlenme sayacı, kilit ekranı) yalnızca Oluştur, Geçmiş › Tekrarla ve widget'tan girilebiliyor.
7. Aynı alev iki farklı seriyi sayıyor (12 hafta / 1 gün). Özet ekranında "yakında" yer tutucusu yayında.
8. Güç Skoru bir halka: 62'nin "100 kişiden 62'si" demek olduğu görünmüyor.

## Yön

Sporcunun kayıt defteri: tek siyah zemin, ince çizgiler, ışık ve cam yok. Hiyerarşiyi kutular ve parıltı değil rakamın
boyu ve boşluk kurar. İmza öğe skorun kendisinden gelir: **100 nokta, 100 kişi**.

| Konu | Karar | Gerekçe |
|---|---|---|
| Yazı | Rakam ve başlıklar SF Pro **sıkışık (condensed)** ağır; gövde SF Pro | Yuvarlak SF her fitness uygulamasının sesi; sıkışık rakam aynı genişlikte daha büyük durur, uzun Türkçe başlıklar sığar, Dynamic Type korunur |
| Yüzey | Cam ve parıltı kalkar; `dsChromeSurface` / `Card` düz çizer. Fotoğraf üstündeki karşılama ve ilk kurulum camlı kalır | 16b'yi tamamlar |
| Kalori renkleri | Aynen (16a); yalnızca arka plan parıltısı kalkar | Renk verinin üstünde kalır, zeminde değil |
| Güç Skoru | `PopulationField`: çan eğrisine dizilmiş 100 nokta, geçtiklerin seviye renginde | Yüzdelik dilimin birebir resmi; süs değil veri |

## Ekranlar

- **Bugün:** gün kartının kutusu kalkar; gün adı sayfanın başlığı olur. Her harekette hedef setin altında sıradaki ağırlık
  (`ProgressionEngine`, canlı antrenmanla aynı hesap) yazar. Haftalık seri alevsiz, "12 hf" olarak yazılır.
- **Plansız gün:** haftada hiç plan yoksa programların günleri seçilebilir liste olarak gelir.
- **Gün sayfası:** hareket › Set Ekle akışı **aynı kalır** (2026-12-09 kullanıcı kararı). Altına ikinci, ayrı bir eylem gelir:
  "Canlı antrenman başlat". Hedefler etiketli yazılır.
- **Canlı antrenman:** tam genişlik satırlar, okunur "önceki", düzenlenen satır tuş takımının üstüne kayar, öneri tam
  okunur, dinlenme çubuğu büyük süre + ince çizgi. Başlatma hatası kullanıcıya gösterilir (D55).
- **Özet:** yer tutucu kart kalkar.
- **Skor, Kas, Kalori, Koç, Profil:** ortak katmanla aynı dünyaya geçer.

## Dokunulmayanlar (kullanıcı kararları)

Sekme sırası ve açılış sekmesi, ikonlu alt çubuk, Başlat → gün sayfası, 16a renkleri, 16c mor grafik, anatomi figürü ve
seviye renkleri, Analiz kart zemini ve `TextTabs`, Koç'un el yazısı selamı, maskot/XP. Toparlanma/yorgunluk tahmini
eklenmez: tanımlı bir ölçüsü yok.

## Doğrulama

iPhone 14 simülatöründe Türkçe ve İngilizce, programlı ve programsız. Yeni mantığın birim testleri yazılır, CI'da koşar.

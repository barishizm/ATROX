# Görev: 6 saat daha, kendi ürününü geliştirmeye devam et

Ürün senin. `docs/GOREV-YAYIN.md`'deki yetki, kalite, test ve "Değişmeyen sınırlar" bölümleri geçerli; `CLAUDE.md`'deki
"kullanıcıya sor" ve "yalnızca isteneni yap" yerine bu yetki uygulanır. Onay bekleme, soru sorma.

## Başlarken

- Güncel `origin/main` üzerinden `claude/polish-6h` aç, taslak PR aç.
- `date +%s` çıktısını `docs/yayin/tur3.md`'ye yaz; dosya varsa değiştirme.
- `AKISLAR-RAPORU.md`, `akislar.md`, `BLOCKED.md` oku. Yapılmış işi yeniden yapma.

## Sıra

1. **Yıpratma testi.** Uygulamayı ilk kez açan biri, her gün kullanan biri ve acemi/hatalı davranan biri gibi kullan:
   uzun metin, uç değer, hızlı art arda dokunuş, çevrimdışı, yarıda kapatma, saat dilimi ve gün değişimi. Bulduğunu düzelt.
2. **Son iki turda eklenenleri sert incele.** Bağımsız alt ajanlarla: hata, veri kaybı, senkron, gereksiz karmaşa.
3. **Performans.** Açılış, sekme geçişi, uzun geçmiş, kamera. Ölç, düzelt, yeniden ölç.
4. **Tutarlılık.** Aynı iş her yerde aynı bileşen, aynı hareket, aynı dil (TR/EN). Fazla olanı sadeleştir.
5. **Bilinen eksikler.** Süreli hareket kaydı (plank; X6): göç ve kod yazılır, sunucu gerektiren kısım bayrakla kapalı.
6. **Geri getiren ve para kazandıran bir-iki özellik.** Önce araştır, gerekçesini yaz; yarım bırakacaksan başlama.

## Döngü

Bir iş → uygula → derle → simülatörde bak → küçük commit → `tur3.md` güncelle → her 3–5 işte push, CI izle. Her işten
sonra geçen süreyi yazdır. Son 45 dakikada yeni iş alma: CI'ı yeşile getir ve raporu yaz.

## Bitiş raporu (`tur3.md`, Türkçe)

Ne düzeldi, ne eklendi, CI durumu, doğrulanamayanlar ve benim elle yapmam gerekenlerin güncel, sıralı tek listesi.

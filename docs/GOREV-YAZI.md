# Görev: Tipografiyi ve bütün metinleri baştan sona elden geçir

Sorun (kullanıcının sözleriyle): yazılar büyük, çok ve uzun; uygulama telefona değil web sitesine yapılmış gibi.
Başlık yeterince açıksa altına açıklama yazılmaz.

`docs/GOREV-YAYIN.md`'deki yetki, kalite, test ve "Değişmeyen sınırlar" geçerli; `CLAUDE.md`'deki "kullanıcıya sor"
ve "yalnızca isteneni yap" yerine bu yetki uygulanır. Süre sınırı yok. Güncel `origin/main` üzerinden
`claude/type-and-copy` aç, taslak PR aç.

## 1. Araştır

`docs/yayin/yazi/arastirma.md` yaz. Başlangıç noktaları:
- Apple HIG Typography ve Dynamic Type (iOS varsayılan 17 pt, en az 11 pt).
- NN/g, "Typography for Glanceable Reading": bir bakışta okumada büyük, büyük harfli ve **normal genişlikli** yazı,
  küçük ve sıkışık olandan hızlı okundu. https://www.nngroup.com/articles/glanceable-fonts/
- https://typetype.org/blog/best-mobile-app-fonts/ (en fazla iki yazı ailesi; küçük ekranda okunurluk).
- Akademik çalışmalar (mobil okuma, metin miktarı, mikrokopi) ve iyi fitness uygulamalarının ekranları.
Kaynakta ne yazıyorsa onu yaz; okumadığın tezi kaynak gösterme.

## 2. Ölç

Her ekranın görüntüsünü al (TR ve EN). Ekran başına: kaç yazı stili, kaç kelime, hangi metin gereksiz. Sonucu
`envanter.md`'ye yaz. Başlangıç bulguları (doğrula): `DSFont.swift` başlık ve rakamlarda ağır, sıkışık yazı
kullanıyor; `dsHero` 52 pt; `.system(size:` 70'ten fazla yerde; `Localizable.xcstrings` içinde dil başına yaklaşık
280 metin 60 karakterden, 112'si 100 karakterden uzun.

## 3. Sistemi kur

- SF Pro'da kalmayı varsayılan al; başka aile ancak görüntülerle açıkça daha iyiyse ve lisansı uygunsa.
- Az sayıda stil, net hiyerarşi. Sıkışık genişlik, ağır kalınlık ve büyük harfli küçük etiketleri sorgula
  (KARARLAR 16d/16e'yi gerekçesiyle değiştirebilirsin).
- 2–3 seçeneği aynı üç ekranda görüntüyle karşılaştır, birini seç, `docs/DESIGN.md`'ye yaz.
- Her yazı `DSFont` belirtecinden gelir; serbest punto kalmaz ve bunu yakalayan bir lint kuralı eklenir.
- Salonda bir bakışta okunması gereken rakamlar (ağırlık, tekrar, dinlenme süresi) küçülüp okunmaz olmasın.

## 4. Metinleri kes

- Başlığı tekrarlayan açıklamayı sil. Alt başlık, ipucu ve boş durum metni yalnızca karar vermeye yarıyorsa kalır.
- Ayrıntı gerekiyorsa "ⓘ" veya ikinci sayfaya taşı. Düğme 1–3 kelime, başlık tek satır hedefi.
- TR ve EN ayrı ayrı doğal yazılır. Kullanılmayan anahtarlar silinir.
- **Kısaltırken anlamı koru:** rıza ve gizlilik metinleri, hukuki metinler, fiyat/deneme/yenileme koşulları,
  sağlık uyarıları, silme onayları ve VoiceOver etiketleri. Rıza metni anlamca değişirse sürümü de değişmelidir;
  bunu `BLOCKED.md`'ye yaz.

## Bitiş koşulu

- Envanterdeki her ekran işlendi; önce/sonra görüntüleri (TR, EN) `docs/yayin/yazi/` altında.
- Ekran başına kelime sayısı ve uzun metin sayısı önce/sonra tablosu.
- iPhone SE, Pro Max, en büyük erişilebilirlik yazı boyutu, açık/koyu: kesilen veya taşan yazı yok.
- PR'daki bütün CI kontrolleri yeşil (`gh api` ile gösterildi).
- Türkçe kısa rapor.

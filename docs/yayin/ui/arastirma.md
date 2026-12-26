# UI turu: araştırma (26 Aralık 2026)

"Okundu" = sayfa açılıp okundu. "Özet" = yalnızca arama sonucundaki özet görüldü; tek başına karar dayanağı yapılmadı.

## Apple: renk ve cam

| Kaynak | Tarih | Bizi ilgilendiren |
|---|---|---|
| [HIG · Color](https://developer.apple.com/design/human-interface-guidelines/color) (okundu) | 16 Aralık 2025 | Camın kendi rengi yoktur. Ana eylemde yazı değil **zemin** renklenir. Rengin az kullanılması, birden çok kontrolün zeminine konmaması önerilir. Özel renklerin açık, koyu ve yüksek kontrastlı hâli olmalı. |
| [HIG · Materials](https://developer.apple.com/design/human-interface-guidelines/materials) (okundu) | 9 Eylül 2025 | Cam kontrollerin katmanıdır, içerik katmanında kullanılmaz. `regular` okunurluğu korur, `clear` yalnızca fotoğraf üstünde. |
| [HIG · Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) (okundu) | 16 Aralık 2025 | Ekran başına bir–iki belirgin düğme. Tercih edilen seçenek boyutla değil stille ayrılır. Dokunma alanı en az 44 pt. |
| [Applying Liquid Glass to custom views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views) (okundu) | tarihsiz, © 2026 | `glassEffect(.regular.tint(…).interactive(), in:)`; yan yana camlar `GlassEffectContainer` içinde; ekrandaki cam sayısı sınırlı tutulur. |
| [WWDC26 · 251 Communicate your brand identity on iOS](https://developer.apple.com/videos/play/wwdc2026/251/) (okundu) | Haziran 2026 | Marka rengi çubuklara değil kayan içeriğe; vurgu rengi yalnızca anlam için (ana eylem, durum, seçim). |
| [WWDC26 · 250 Principles of great design](https://developer.apple.com/videos/play/wwdc2026/250/) (okundu) | Haziran 2026 | En önemli öğe en belirgin olandır; renkler açık ve koyuda ayrı ayrı düşünülür. |
| [WWDC26 · 269 What's new in SwiftUI](https://developer.apple.com/videos/play/wwdc2026/269/) (bir kısmı okundu) | Haziran 2026 | Cam, 2027 sürümlerinde kod değişmeden yeni görünümü alır ve kullanıcının cam sürgüsüne kendiliğinden uyar. |
| [SwiftUI updates](https://developer.apple.com/documentation/updates/swiftui) (Haziran ve Eylül 2026 bölümleri okundu) | 2026 | iOS 27'de cam veya düğme stili için yeni API yok; `.glass`, `.glassProminent`, `glassEffect` iOS 26'dan geliyor, yani en düşük sürüm değişmeden kullanılır. |
| [iOS 27 sürüm notları](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) (kısmen okundu) | 2026 | Okunan bölümde camla ilgili bir madde yok. **Belgenin tamamı okunmadı.** |
| [MacRumors · Tone Down Liquid Glass](https://www.macrumors.com/how-to/ios-27-tone-down-liquid-glass-transparency/) (okundu) | 14 Eylül 2026 | Sürgü Ayarlar › Görünüm › Liquid Glass'ta; sol uç neredeyse saydam, sağ uç yoğun buzlu, orta varsayılan. [GadgetBond](https://gadgetbond.com/apple-liquid-glass-transparency-slider-wwdc-2026/) (9 Haziran 2026) sağ ucu "tamamen opak" diye anlatıyor; simülatörde kendimiz bakacağız. |

**Kararla çelişki, açıkça:** Apple tek renkli düğme önerir; kullanıcı düğmelerin çoğunun renkli cam olmasını istiyor. Çözüm: yalnızca ana
eylem dolu renk, kalanlar aynı rengin düşük yoğunluğu. Böylece ailenin tamamı renkli, sıralama yine ilk bakışta belli.

**Sonra değişti:** kullanıcı tur sırasında beyaz düğme ve renksiz cam istedi. Geçerli olan KARARLAR 16k; bu, Apple'ın önerisine de uyuyor.

## "Yapay zekâ yapımı" görünen renkler

| Kaynak | Tarih | Bulgu |
|---|---|---|
| [Mowgli · Why every AI-built app looks the same](https://mowgli.ai/blog/why-ai-built-apps-look-the-same) (okundu; satıcı blogu) | 1 Ekim 2026, güncelleme 4 Aralık 2026 | Klişeler: indigo/mor geçişler, siyaha yakın zemin + tek neon vurgu, krem + kiremit. Çare yasak listesi değil, rengi ürünün konusundan çıkarmak. |
| [Creative Mind Habits](https://www.creativemindhabits.com/posts/2026-11-05-how-to-remove-the-purple-gradient-hero-from-a-vibe-coded-app/) (okundu) | 5 Kasım 2026 | Tek marka rengi, geçişsiz düz zemin, 4.5:1 kontrast. |
| [Evil Martians · OKLCH](https://evilmartians.com/chronicles/oklch-in-css-why-quit-rgb-hsl) (okundu) | 17 Eylül 2025 | Açıklık (L) ve doygunluk (C) sabit tutulup yalnızca ton değişince renkler eşit ağırlıkta görünür. Ara renkleri böyle kuracağız. |

## 2027 renk yönü

- [Homes & Gardens · 2027 color trends](https://www.homesandgardens.com/decor/paint/color-trends-2027) (özet): patlıcan moru ve nar kırmızısı öne çıkıyor.
- [Toneandfit · 2027](https://toneandfit.app/blog/color-trends-2027/) (özet): koyu çam yeşili (yaklaşık `#1C5247`).
- [WGSN × Coloro](https://www.wgsn.com/en/wgsn/press/press-releases/wgsn-and-coloro-reveal-colour-year-2027-luminous-blue-and-s-s-27-key) (özet, 29 Nisan 2025): 2027 rengi "Luminous Blue". Kullanıcı maviden uzaklaşmak istediği için izlenmedi.
- Pantone 2027 için "Aqua Splash" adı geçiyor; resmî duyurudan **doğrulanmadı**.

## Ödüllü sağlık ve fitness uygulamaları, 2026

- [Apple Design Awards 2026](https://developer.apple.com/design/awards/) (okundu): finalistler The Outsiders (antrenman hazırlık skoru) ve Harvee (toparlanma). Kazanan
  Tide Guide'ın paleti konusundan, yani günün saatine göre gökyüzünden geliyor; Moonlitt camı iyi kullandığı için övülüyor.
- [App Store Awards 2026](https://www.apple.com/newsroom/2026/12/apple-reveals-the-winners-of-the-2026-app-store-awards/) (özet, 3 Aralık 2026): Apple Watch uygulaması Bevel, sağlık ve antrenman.
- WHOOP ([inceleme](https://www.925studios.co/blog/whoop-design-breakdown), özet): siyaha yakın zemin, renk yalnızca durum anlatır.
- Gentler Streak ([inceleme](https://www.floow.design/aso-screens/gentler), özet): her özelliğe ayrı renk tanınırlığı zayıflatıyor. Bizdeki Kalori/Su/Oruç renkleri için ders:
  hepsi tek aileden gelmeli.
- Bu uygulamaların ekranları tek tek gezilmedi; yalnızca yazılı kaynaklara bakıldı.

## Buradan çıkan ilkeler

1. Renk konudan gelsin: spor salonu, demir, tebeşir, ter, emek. Hazır yazılım mavisi değil.
2. Saf siyah + neon yok; zemin ana rengin çok koyu bir tonu olsun.
3. Bir eylem rengi, bir emek rengi (rekor, seri), bir "tamam" rengi. Kalanlar bu üçüyle aynı doygunlukta.
4. Yeşil "tamam", kırmızı "sil/hata" anlamını korusun; ana renk bunlarla karışmasın.

# Yazı sistemi: üç seçenek

Aynı boyutlar ve aynı metinle, yalnızca yazının kesimi değiştirildi. Ekranlar: Antrenman (Bugün), canlı antrenman (dinlenirken), Güç
Skoru. Türkçe, koyu görünüm; geçici bir Debug anahtarıyla çekildi, anahtar karardan sonra silindi.

| Seçenek | Başlık ve rakam | Gövde |
|---|---|---|
| **a** | SF Pro, normal genişlik, semibold/bold | SF Pro |
| **b** | SF Pro Condensed, bold (eski kesimin küçültülmüş hâli) | SF Pro |
| **c** | SF Pro Rounded, semibold/bold | SF Pro |

Görüntüler (sütunlar a, b, c):

- [iPhone 14](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/yazi/secenekler/iphone14.jpg)
- [iPhone SE](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/yazi/secenekler/iphone-se.jpg)
- [iPhone SE, en büyük erişilebilirlik boyutu](https://github.com/barishizm/ATROX/blob/03250dc1c70d7f23eab5df7f6cf85c41bc4e5392/docs/yayin/yazi/secenekler/iphone-se-en-buyuk-yazi.jpg)

SE görüntülerinde bazı canlı antrenman karelerinin üstünde ilk dinlenmede bir kez çıkan bildirim sayfası var; karşılaştırma altındaki
satırlardan yapıldı.

## Görülen

| | a | b | c |
|---|---|---|---|
| Rakam ("72,5", "1:58") | Aralar açık, virgül ayrı duruyor | Dar; rakamlar ve virgül birbirine yaklaşıyor | a ile aynı genişlik, uçlar yuvarlak |
| Gövdeyle uyum | Tek yazı gibi | Başlık afiş, altı uygulama gibi | İki ayrı tasarım yan yana |
| iPhone SE'de sığma | Tarih kısa biçime geçiyor ("24 Ara Per") | Uzun tarih sığıyor | a gibi |
| En büyük boyut | Bugün sayfası ekrandan geniş | Sığıyor | a gibi |

## Karar: a

- Bir bakışta okunması gereken rakamlar normal genişlikte daha ayrık duruyor; `arastirma.md`'deki okuma deneyleri de aynı yönü gösteriyor.
- b'nin tek kazancı yer. O yer yazıyı sıkıştırarak değil, metni kısaltarak ve en büyük boyutlarda sütunları alt alta dizerek bulundu
  (`AdaptiveRow`); görüntüdeki taşma bu düzeltmeden öncesine ait.
- c okunurluk kazandırmıyor, ikinci bir yazı karakteri getiriyor.

Bu bir göz karşılaştırmasıdır; kullanıcıyla okuma hızı ölçülmedi.

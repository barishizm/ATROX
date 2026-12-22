# Yayın çalışması durumu

- Başlangıç: `1797982217` (2026-12-23 01:30 EET)
- Dal: `claude/release-mission` (origin/main c8a822d üzerinden)
- Higgsfield: başlangıç kredisi 74,83; üst sınır 37,4. Harcanan: 0
- "Önce" görüntüleri: `docs/yayin/once/` (43 ekran, iPhone 14, EN, koyu)

## Denetim bulguları (23 Aralık, 02:00)

Kod tabanı ve görünüm iyi durumda; açık yaralar şunlar:

1. **İlk gün "vay" anı yok.** Kurulum rızalardan sonra boş kalori sayfasına düşüyor. Ürünü ayıran Güç Skoru görülmüyor.
   Pro da ilk gün hiç anlatılmıyor (denemelerin büyük kısmı ilk gün başlıyor: RevenueCat 2026).
2. **Ödeme duvarı:** satın alma düğmesi ilk ekranda görünmüyor, denemenin nasıl işlediği anlatılmıyor.
3. **Koç onayı** alıcıyı "üçüncü taraf bir yapay zekâ hizmeti" diye geçiyor; 5.1.2(i) için adı (DeepSeek) ilk ekranda olmalı.
4. **Antrenman özeti** en değerli an ama düz bir kutu listesi: skor değişimi yok, paylaşım yok, kutlama yok.
5. **Maskot** hareketsiz bir resim; yalnızca zıplıyor.
6. **Hedef yok** (ör. "bench 100 kg") ve geriye bakış yok (ay/yıl özeti): geri getiren iki özellik eksik.
7. iPhone Duo hiç denenmedi; yalnızca dikey kullanım, tek sütun.
8. P026: 5 harekette talimat boş; Türkçe adların kalitesi gözden geçirilmedi.
9. Mağaza görüntüleri ve tanıtım videosu yok (P103).

## Yol haritası (öncelik sırasıyla)

- [ ] R1 Koç ve yemek onayında alıcının adı; P101 metinleriyle uyum
- [ ] R2 Kurulum sonu: ilk Güç Skoru (tek hareket, atlanabilir) → skor açılışı → Pro teklifi (kapatılabilir)
- [ ] R3 Ödeme duvarı: düğme hep görünür, deneme zaman çizelgesi, deneme bitmeden hatırlatma, ücretsiz/Pro karşılaştırması
- [ ] R4 Canlı maskot: göz kırpan, bakan, tepki veren; her yerde aynı bileşen
- [ ] R5 Antrenman özeti: kutlama, sayaçlar, skor değişimi, paylaşım
- [ ] R6 Hareket hedefi: hedef kilo, ilerleme, tahmini tarih (tahmin Pro)
- [ ] R7 Yıl/ay özeti: hikâye biçiminde, paylaşılabilir
- [ ] R8 Canlı antrenman: hareket, dinlenme halkası, set bitişi
- [ ] R9 Sekme, düğme ve sayfa geçişleri; grafik çizimi ve seçim
- [ ] R10 iPhone Duo: açık ve kapalı ekran
- [ ] R11 P026 eksikleri
- [ ] R12 Boş/yükleniyor/hata durumları, büyük yazı, açık görünüm, TR turu
- [ ] R13 Widget'lar ve kilit ekranı
- [ ] R14 Mağaza görüntüleri, tanıtım videosu, inceleme notları
- [ ] R15 Güvenlik, senkron ve çökme taraması; taslak PR, CI yeşil

## Günlük


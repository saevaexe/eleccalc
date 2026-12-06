# F4 — PDF rapor · Şartname TASLAĞI (2026-12-06)

Durum: **kesin (2026-12-06), 4 karar kullanıcı onaylı.** F3 ACCEPTED (ELC-045), commit 6a50582.
Sahip (ELC-044 sonrası): Claude (şartname + kod + test + pbxproj) · Codex (bağımsız kabul: kod incelemesi, sayı,
ekran) · Kullanıcı (ürün kararları, sürüm).

## Amaç
Devre Doğrulama sonucunu, müşteriye ya da denetçiye verilebilecek tek bir PDF dosyası olarak paylaşmak.
Ekranda görünen her değer ve karar raporda aynen yer alır; rapor yeni hesap yapmaz.

## Kapsam (v1)
- Yalnız **Devre Doğrulama** raporu. Kablo kesiti, kısa devre, trafo raporları F4.1 adayı.
- Premium (F3 zaten premium; ayrıca kapı gerekmez).
- Bağımlılık yok: `UIGraphicsPDFRenderer` + `NSAttributedString` çizimi, çok sayfa. Metin seçilebilir (görüntü değil).

## Rapor içeriği (sıra)
1. Başlık: "Devre Doğrulama Raporu", proje adı, firma, hazırlayan, tarih (yerel biçim), ElecCalc sürümü.
2. Özet: üç durumdan biri (metin + ikon karakteri; renk tek başına anlam taşımaz). Sağlanmayan koşullar ve
   doğrulanamayan koşulların "ne girilmeli" satırları özetin altında listelenir.
3. Girdiler tablosu: yük (P ya da I, cosφ, faz), kablo (malzeme, yalıtım, döşeme, ortam, devre sayısı, faz/PE kesiti,
   uzunluk, x), gerilim düşümü sınırı, koruma (cihaz, In, Ii, Icu, I²t), kaynak (U, kVA, uk, Pk, Sk" maks/min,
   tolerans, doğrulanmış maks). Boş isteğe bağlı alanlar "girilmedi" yazar.
4. Beş koşul bölümü: başlık, karar, standart maddesi, kural, değerler (ekrandaki `checks(_:)` ile aynı metin).
5. Varsayımlar: `assumption.circuitVerification` + "model hesabıdır; ölçüm ve mühendislik kontrolünün yerini tutmaz".
6. Her sayfada altbilgi: sayfa n / N, oluşturma tarihi.

## Mimari
- `CircuitVerificationReport` (saf model, Foundation): `make(form:result:metadata:) -> Report`
  (başlık alanları + bölümler `[Section(title, rows: [(label, value)], verdict?)]`). Ekran kartları da bu modelden
  beslenecek şekilde `checks(_:)` metni buraya taşınır: **tek kaynak**, ekran ve PDF ayrışamaz.
- `PDFReportRenderer` (UIKit, Components): `render(_ report:, paper:) -> Data`. Sayfalama satır yüksekliği ölçülerek.
- Görünüm: sonuç kartlarının altında "PDF rapor" düğmesi → proje adı sorulan kısa sayfa → `ShareLink` (dosya adı
  `ElecCalc-<proje>-<yyyy-MM-dd>.pdf`, dosya adı karakterleri temizlenir).
- Ayarlar: "Rapor bilgileri" bölümü — firma adı, hazırlayan (`@AppStorage`). Boşsa raporda satır çıkmaz.

## Kabul testleri
| # | Durum | Beklenen |
|---|---|---|
| R1 | F3 vaka A, proje "Test", firma boş | PDF ≥ 1 sayfa; PDFKit metninde "Kısmen doğrulandı", "37,358", "1,7734", "601,0442", "IEC 60364-4-43"; "Firma" satırı yok |
| R2 | Vaka B | "Uygun değil"; sağlanmayan iki koşul özette ilk sırada |
| R3 | Rapor modeli = ekran | Beş bölümün değer metni `checks(_:)` çıktısıyla birebir aynı (tek kaynak testi) |
| R4 | Uzun proje adı + 8 dil | Taşma yok; tr, fr, ja sayfalarında metin kesilmiyor (görsel) |
| R5 | Çok sayfa | Yapay uzun varsayım metniyle sayfa ≥ 2, altbilgi "2 / 2" |
| R6 | Girdi değişince | Sonuç temizlenince rapor düğmesi kaybolur (bayat rapor üretilemez) |
| R7 | Dosya adı | "Proje/1:A" → `ElecCalc-Proje-1-A-2026-12-06.pdf` |

## Kullanıcı kararları (onay 2026-12-06)
1. v1 yalnız Devre Doğrulama; kablo kesiti / kısa devre / trafo raporları F4.1.
2. Firma adı + hazırlayan Ayarlar'da; proje adı her raporda sorulur; logo yok.
3. Kâğıt bölgeye göre: ABD/Kanada Letter, diğerleri A4.
4. Rapor uygulama dilinde.

## Aynı işte
- Ayarlar "Hesaplayıcı sayısı" sabit 15 yazıyor; F3 ile 16 oldu → `CalculationCategory.allCases.count`.

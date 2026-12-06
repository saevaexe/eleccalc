# ElecCalc — Pro Yol Haritası (2026-12-05)

Sahip (ELC-044, 2026-12-06): Claude (plan, şartname, kod, test, pbxproj) · Codex (bağımsız kabul: kod, sayı, ekran) · Kullanıcı (onay, sürüm, müşteri yazışması)
İletişim: `wl` günlüğü (`ELC-` kayıtları). Bu dosya yalnız planı tutar; durum günlükte izlenir.

## Çalışma kuralı (her faz için aynı döngü)

1. **Şartname** — Claude `REQUEST` yazar: kapsam, dokunulacak dosyalar, formüller + standart maddesi,
   sayısal kabul testleri (girdi → beklenen çıktı, tolerans). Tablo değerleri ezberden değil kaynaktan.
2. **ACK** — Codex okur; belirsizlik varsa koda dokunmadan `QUESTION`.
3. **Uygulama** — Codex kodlar + test; `DONE` kaydında değişen dosyalar, test komutu/sonucu, kalan risk.
4. **Denetim** — Claude kodu ve sayıları bağımsız hesapla karşılaştırır, simülatörde (fr + tr) ekranı görür.
   Uygunsa `ACCEPTED`, değilse aynı faz içinde düzeltme isteği.
5. **Onay** — Kullanıcı commit/sürüm kararını verir. **Aynı anda tek faz açık**; önceki faz ACCEPTED olmadan
   sonrakinin koduna başlanmaz (şartname hazırlığı paralel olabilir).

Genel kabul ölçütleri (her faz): `xcodebuild test` tamamı yeşil · 8 dilde yerelleştirme · iPad `maxWidth: 600` ·
girdi `Double(localizedInput:)` · varsayım notu güncel · premium kapısı doğru.

## Fazlar

### F0 — Müşteri düzeltmesi (sürüm 1.3.2) ✓
Claude'un acil yazdığı kod (Codex alanında, commitlenmedi): yerel sayı ayrıştırma (fr "2 886,75"),
geçersiz alan uyarısı, güçten akım (I = P/(√3·U·cosφ)), kablo kesitinde birleşik boyutlandırma
(gerilim düşümü + taşıma kapasitesi + kT/kG + paralel kablo). 126 test yeşil.
- Codex: kod incelemesi, gerekirse düzeltme, commit, build 15.
- Kullanıcı: TestFlight/submit; Carl'a yanıt (Claude Fransızca taslak hazırlar).

### F1 — Kısa devre motoru (IEC 60909 / IEC 60364-4-41)
- Şebeke kaynak empedansı (OG kısa devre gücü Sk"), trafo R/X ayrımı (Pk'dan), kablo R/X.
- c faktörü: maksimum ve minimum ayrı (değerler IEC 60909-0 Tablo 1'den doğrulanacak).
- Minimum hesapta iletken direnci yüksek sıcaklıkta.
- Faz-toprak arızası çevrim empedansıyla: Ik1 = c·U0 / |Zkaynak + Zfaz + ZPE| (mevcut U/(2Z) kaldırılır).
- Çıktılar: Ik3max, Ik1min, ip. Ekran: ileri seviye alanlar katlanır bölümde.

### F2 — Koruma kontrolü (IEC 60364-4-43 / 4-41, IEC 60898 / 60947-2)
Uygulama (ELC-026): Kısa devre ekranında isteğe bağlı "Koruma cihazı kontrolü" bölümü; aşırı yük (Ib ≤ In ≤ Iz, I2) kesici ekranında kalır.
Kaynaklar doğrulandı: IEC 60898-1 Tablo 2/7, IEC 60947-2 7.2.1.2.4 (±%20) ve Tablo 6 (1,30), IEC 60269-1 gG (2,1/1,9/1,6), k = IEC 60949 formülüyle.
- Ib ≤ In ≤ Iz ve I2 ≤ 1,45·Iz.
- Kısa devre termik dayanımı: k²S² ≥ I²t (k: Cu/Al × PVC/XLPE).
- MCB B/C/D anlık açma üst sınırı (5/10/20 × In) ≤ Ik1min → otomatik kesme sağlanıyor mu.
- TN açma süresi ilkesi (0,4 s / 5 s) metinle açıklanır; sigorta eğrisi bu fazda yok.
- Karar sözleşmesi (ELC-018/021): Ik1min `.estimated` → "doğrulanamadı"; `.calculated` → yalnız model koşullarında
  "hesapla uygun (model)". Icu/Icn ≥ Ik3max kontrolü YAPILMAZ ya da "doğrulanamadı" döner: F1 Ik3max nominal ρ20/S
  tahminidir, doğrulanmış üst sınır değil; kullanıcı dağıtım şirketi/üretici beklenen akımını girerse o değer kullanılır.

### F3 — Devre doğrulama (yeni premium hesaplayıcı) ✓ 6a50582
Tek ekranda yük → kablo → koruma → kısa devre; sonuç "Uygun ✓" ya da sağlanmayan koşul ve nedeni.
F1 + F2 + kablo boyutlandırma motorlarını birleştirir, yeni motor formülü yazmaz.

### F4 — PDF rapor (premium)  ← ŞU AN (taslak F4_SARTNAME.md)
Önce Devre doğrulama için; sonra kablo kesiti / kısa devre / trafo. Proje adı, firma adı (ayarlardan),
girdiler, formüller, standart maddeleri, tarih, uyarı notu. Paylaşım sayfasıyla dışa aktarım.

### F5 — Taşıma kapasitesi tablosu genişletme
Diziliş seçimi (demet / tek katman tava / aralıklı — IEC 60364-5-52 B.52.17, B.52.20, B.52.21),
300–630 mm² taban değerleri. Claude değerleri kaynaktan tablo olarak verir, Codex girer; çift kontrol.
F0'dan devreden: toprak altı B.52.19 katsayılarının 7–20 devre değerleri kaynaktan doğrulanacak.

### F6 — Bina yük hesabı (yeni premium hesaplayıcı)
Yük listesi, eşzamanlılık katsayısı, talep gücü → akım → kablo kesitine aktarım.

## Bekleyen ürün kararları (kullanıcı)
- Kablo kesitindeki yeni ileri özellikler ücretsiz mi kalsın? Öneri: evet (şikâyet bu ekrandan geldi).
- Devre doğrulama + PDF rapor premium. **Karar 2026-12-06: evet** (F3 v1: tek kablo, TN + trafo, üç durumlu sonuç; şartname F3_SARTNAME.md).

## Sonraki sürüm — yeni diller

- **Kullanıcı kararı (2026-12-06):** Basitleştirilmiş Çince (`zh-Hans`) ve Korece (`ko`) sonraki sürüm kapsamına alındı. Geleneksel Çince (`zh-Hant`) ayrı aday olarak değerlendirilecek.
- Uygulamada hesaplayıcılar, elektrik terimleri, hata ve varsayım metinleri, paywall ve PDF raporlarını kapsa. Çin yazı karakterlerini, sayı/birim biçimlerini, PDF satır kırılımlarını ve çeviri belirteçlerini gerçek paket üzerinde kontrol et.
- App Store tarafında metadata fabrikasında dil eşlemesini, açıklamayı, yayın notunu ve ekran görüntülerini hazırla. Anahtar sözcükleri hedef pazardaki arama diline göre araştır. Mağaza dilini ve ülke erişilebilirliğini ayrı kontrol et.
- Lehçe (`pl`) için Polonya mağazasındaki mevcut gösterim, ilk indirme ve dönüşümü, yerel elektrik hesaplayıcı aramalarını ve rakiplerin dil kapsamını araştır. Araştırma sonucunu görmeden sürüm kapsamına alma. Meksika İspanyolcası (`es-MX`) ve Arapça (`ar`) sonraki adaylar.
- Aday sırasını ülke bazındaki indirme, ürün sayfası dönüşümü ve destek taleplerine göre doğrula. Bu kalem, mevcut sürüm kapanışının ardından açılacak.

## Sonraki adaylar (sıra yok)
Ekranlar arası değer aktarma · ülke varsayılanları (BE/FR/DE/TR) · kompanzasyonda harmonik/şok bobini ·
motor yol verme + gerilim çökmesi · topraklamada çoklu kazık + TT RCD · jeneratör · UPS/akü · GES · EV şarj.

## Sürüm eşlemesi
1.3.2 = F0 · 1.4 = F1+F2 · 1.5 = F3+F4 · 1.6 = F5+F6

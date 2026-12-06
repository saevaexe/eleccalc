# F3 — Devre doğrulama · Şartname TASLAĞI (2026-12-06)

Durum: **kesin (2026-12-06).** Ürün kararları kullanıcı onaylı; F2 + reaktans ACCEPTED (ELC-040). REQUEST: ELC-041.
Sahip: Claude (şartname, sayı denetimi) · Codex (kod, test, pbxproj) · Kullanıcı (ürün kararları, commit/sürüm)

## Amaç
Tek ekranda yük → kablo → koruma cihazı → kaynak. Sonuç, koşul listesiyle birlikte üç durumdan biri olur:
- **Uygun (model)**: tüm koşullar `.satisfied`
- **Uygun değil**: en az bir koşul `.notSatisfied` (ilk sırada gösterilir, nedeniyle birlikte)
- **Kısmen doğrulandı**: `.notSatisfied` yok, en az bir koşul `.unverifiable`. Eksik veri listelenir.

Yol haritasında "Uygun ✓ ya da sağlanmayan koşul" yazıyor. ELC-018/021 karar sözleşmesi gereği üçüncü durum şart:
doğrulanamayan bir koşul varken "Uygun ✓" gösterilmez.

**Yeni motor formülü yazılmaz.** Yalnız mevcut motorlar birleştirilir: `CableSectionEngine`, `CableAmpacityEngine`,
`ShortCircuitEngine.calculate`, `BreakerSelectionEngine` (F2 bölümü).

## Kapsam (v1)
- Sistem: TN, AG trafo kaynağı (F1 girdileri). Hat gerilimi U (100–1000 V), U0 = U/√3.
- Devre: 3 faz ya da 1 faz (faz-nötr, U0). Faz başına **tek kablo** (n = 1).
- Cihaz: `ProtectiveDevice` (MCB B/C/D, MCCB, gG). MCCB'de In = Ir ayarı; Ii isteğe bağlı.
- Kapsam dışı (ekranda tek satır not): paralel kablo, TT/IT, dağıtım panosu Ze/Zs girişi, seçicilik, RCD.
  Bunlar F3.1 adayı.

## Girdiler
| Grup | Alan | Zorunlu | Not |
|---|---|---|---|
| Yük | P (kW/kVA/MW/MVA) ya da I (A), cosφ (vars. 0,85), faz | evet | `PowerInputFields`, `Double(localizedInput:)` |
| Kablo | malzeme, yalıtım, döşeme, ortam °C, devre sayısı, faz kesiti, PE kesiti (boşsa = faz), uzunluk, x (vars. 0,08 Ω/km) | evet (PE hariç) | "Kesit öner" düğmesi `CableSectionEngine.size` ile doldurur; öneri n > 1 ise alan doldurulmaz, not gösterilir |
| Gerilim düşümü sınırı | % (vars. 4) | evet | |
| Koruma | cihaz, In, (MCCB) Ii, Icu/Icn, üretici I²t | cihaz + In evet | |
| Kaynak | trafo kVA, uk %, Pk, Sk" maks/min, tolerans ±6/±10, beklenen maks akım (doğrulanmış) | kVA + uk evet | F1 ekranıyla aynı alanlar, katlanır bölümde |

## Koşullar (sıra ekranda da aynı)
1. **Aşırı yük** (IEC 60364-4-43 §433.1): Ib ≤ In ≤ Iz ve I2 ≤ 1,45·Iz,
   I2 = `conventionalTrippingFactor(device, In)`·In, Iz = `baseAmpacity`·kT·kG (kG: `sizingGroupingFactor(circuitCount)`).
   Tablo değeri yoksa (ör. Al 1,5 mm²) Hesapla pasif olur (`canCalculate`).
2. **Gerilim düşümü** (IEC 60364-5-52 Ek G): `CableSectionEngine.voltageDropPercent` ≤ sınır. 1 fazda U0 ve k = 2.
3. **Otomatik kesme / ani açma eşiği** (60364-4-41 §411.4.4): `disconnectionVerdict` (Ik1 min, basis).
4. **Isıl dayanım** (§434.5.2): `thermalCheck` (I²t yoksa doğrulanamadı).
5. **Kesme kapasitesi**: `breakingCapacityVerdict` (Icu girilmediyse koşul "doğrulanamadı: Icu/Icn girilmedi").

Yeni kod, `CircuitVerificationEngine.verify(...) -> CircuitVerificationResult` olur (yeni dosya, pbxproj Codex'te).
Sonuçta koşul başına `ProtectionVerdict` ve gösterilen ara değerler (Ib, Iz, I2, ΔU %, Ik1min, Ia, Ik3max, k²S²) yer alır.
Aşırı yük ve gerilim düşümü de `ProtectionVerdict` döndürür: tek karar türü.

## Kabul testleri (beklenenler Python ile bağımsız hesaplandı, F1 formülleri yeniden yazılarak)
Ortak kaynak: 400 V, 630 kVA, uk %4, Pk 6,5 kW, Sk" maks 500 / min 250 MVA, ±10 %. Kablo Cu PVC, kanal (B1), x 0,08 Ω/km,
3 faz, cosφ 0,85, sınır %4, MCB C. Tolerans: akımlar ±0,01 A, yüzde ±1e-4.

| # | Girdi | Beklenen |
|---|---|---|
| A | 22 kW, 10/10 mm², 60 m, 30 °C, 1 devre, C40 | Ib 37,3580 · Iz 50 · I2 58 ≤ 72,5 ✓ · ΔU %1,7734 ✓ · Ik1min 601,04 ≥ Ia 400 ✓ · Ik3max 2368,92 · I²t/Icu yok → **Kısmen doğrulandı** |
| A+ | A + I²t 100 000 A²s + Icu 6000 A + doğrulanmış maks 5000 A | k²S² 1 322 500 ✓ · 6000 ≥ 5000 ✓ → **Uygun (model)** |
| B | 9 kW, 2,5/2,5 mm², 250 m, C16 | Ib 15,2828 · Iz 21 ✓ · ΔU %11,8822 ✗ · Ik1min 35,94 < 160 ✗ → **Uygun değil** (2 koşul) |
| C | A, ortam 40 °C (kT 0,87), 2 devre (kG 0,80) | Iz 34,80 → In 40 > Iz ✗ · I2 58 > 50,46 → **Uygun değil** (aşırı yük) |
| D | A, Sk" min boş | Ik1min `.estimated` → koşul 3 doğrulanamadı (estimatedMinimum) → en iyi durum **Kısmen doğrulandı** |
| E | Kesit öner: 400 A, 300 m (ELC-031 vakası) | öneri n ≥ 2 → alan doldurulmaz, "paralel kablo v1'de doğrulanmaz" notu |
| F | Tutarlılık | Her koşulun ara değeri ilgili motorun aynı girdili doğrudan çağrısına birebir eşit |

## Arayüz
- Yeni kategori `circuitVerification`, **premium**. Home'da kablo kesitinin yanında. SF Symbol `checkmark.shield`.
- Üstte özet rozeti (3 durum, renk + ikon + metin; renk tek başına anlam taşımaz), altında 5 koşul kartı.
  Her kartta değer, eşik ve standart maddesi var. Doğrulanamayan kartta "Ne girilmeli" satırı bulunur.
- Kaynak ve koruma ayrıntıları katlanır bölümde. iPad `maxWidth: 600`. 8 dil. `AssumptionNoteView`:
  TN, tek kablo, model koşulları, Ik3max tahmin.
- Geçmiş kaydı: özet durum + Ib/kesit/cihaz.

## Ürün kararları (kullanıcı onayı 2026-12-06)
1. F3 **premium**; paywall özellik listesine "Devre doğrulama" eklenir (8 dil).
2. v1: paralel kablo yok, kaynak yalnız TN + trafo. Pano Ze girişi F3.1 adayı.
3. Üç durumlu sonuç: Uygun (model) / Uygun değil / Kısmen doğrulandı.

## Aynı işte kapatılacak F2 takipleri (ELC-040)
- `sc.check.breaking.detail` 8 dilde "Kural: kapasite ≥ Ik maks · kapasite %1$@ kA · kablo başı tahmini %2$@ kA" biçimine (iddia değil kural).
- `assumption.shortCircuit` MCB 5/10/20 × In cümlesine IEC 60898-1 kapsamı (≤ 440 V fazlar arası, In ≤ 125 A) eklenir.

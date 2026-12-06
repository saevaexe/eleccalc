import Foundation

struct BreakerSelectionEngine {
    /// MCB standart anma akımları (A)
    static let mcbRatings: [Double] = [6, 10, 13, 16, 20, 25, 32, 40, 50, 63]

    /// MCCB standart anma akımları (A)
    static let mccbRatings: [Double] = [
        16, 25, 32, 40, 50, 63, 80, 100, 125, 160,
        200, 250, 315, 400, 500, 630, 800, 1000, 1250, 1600
    ]

    /// gG sigorta standart anma akımları (A)
    static let fuseRatings: [Double] = [
        2, 4, 6, 10, 16, 20, 25, 32, 40, 50,
        63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630
    ]

    /// Yük akımı hesabı: Ib = P(kW) × 1000 / (√3 × U × cosφ)  [3 faz]
    ///                    Ib = P(kW) × 1000 / (U × cosφ)        [1 faz]
    static func loadCurrent(powerKW: Double, voltage: Double, cosPhi: Double, isThreePhase: Bool) -> Double {
        if isThreePhase {
            return (powerKW * 1000.0) / (sqrt(3.0) * voltage * cosPhi)
        } else {
            return (powerKW * 1000.0) / (voltage * cosPhi)
        }
    }

    /// Ib ≤ In olan ilk standart MCB değeri
    static func recommendedMCB(loadCurrent: Double) -> Double? {
        mcbRatings.first { $0 >= loadCurrent }
    }

    /// Ib ≤ In olan ilk standart MCCB değeri
    static func recommendedMCCB(loadCurrent: Double) -> Double? {
        mccbRatings.first { $0 >= loadCurrent }
    }

    /// Ib ≤ In olan ilk standart sigorta değeri
    static func recommendedFuse(loadCurrent: Double) -> Double? {
        fuseRatings.first { $0 >= loadCurrent }
    }

    /// Koruma kontrolü (MCB/MCCB): Ib ≤ In ≤ Iz (IEC 60364-4-43 §433.1)
    /// Devre kesicilerde I₂ ≤ 1.45×In olduğundan ikinci koşul kendiliğinden sağlanır.
    static func checkProtection(loadCurrent: Double, breakerRating: Double, cableAmpacity: Double) -> Bool {
        loadCurrent <= breakerRating && breakerRating <= cableAmpacity
    }

    /// Koruma kontrolü (gG sigorta): Ib ≤ In ve I₂ ≤ 1.45×Iz (IEC 60364-4-43 §433.1)
    /// I₂ = sözleşmeli erime akımı (IEC 60269-1): In ≤ 4 A 2,1·In; 4 < In < 16 A 1,9·In; In ≥ 16 A 1,6·In
    static func checkFuseProtection(loadCurrent: Double, fuseRating: Double, cableAmpacity: Double) -> Bool {
        loadCurrent <= fuseRating
            && conventionalTrippingFactor(device: .fuseGG, rating: fuseRating) * fuseRating <= 1.45 * cableAmpacity
    }
}

// MARK: - F2 Koruma kontrolü (IEC 60364-4-41 / 4-43, IEC 60898-1, IEC 60947-2, IEC 60269-1)
//
// Karar sözleşmesi (ELC-018/021/025):
// - Ik1 min .estimated → her iki yönde "doğrulanamadı" (ELC-028: sıcak R20 varsayımı Sk etkisini tersine çevirebilir)
// - Ik1 min .calculated → yalnız ani açma EŞİĞİ kontrolü: Ia ≤ Ik1 min "uygun (model)". Eşik altı yalnız
//   "ani açma sağlanmıyor" demektir; TN süresi cihaz eğrisiyle yine sağlanabilir (arayüz notu).
// - MCCB: 1,2 × Ii eşik kontrolüdür; t < 0,1 s iddiası yok (IEC 60947-2 ani açtırıcı testi 0,2 s) → üretici süresi notu
// - Icu/Icn kontrolü F1 Ik3 max tahminiyle "uygun" demez; doğrulanmış beklenen akım girilirse o kullanılır
// - I²t: k²S² ancak üretici geçirgen enerji verisiyle karşılaştırılır

enum ProtectiveDevice: String, CaseIterable, Hashable {
    case mcbB, mcbC, mcbD, mccb, fuseGG
}

enum ProtectionVerdict: Equatable {
    case satisfied            // koşul sağlanıyor (model ya da girilen üretici/şebeke verisi)
    case notSatisfied
    case unverifiable(ProtectionUnverifiableReason)
}

enum ProtectionUnverifiableReason: Equatable {
    case estimatedMinimum          // Ik1 min tahmini (Sk" min yok)
    case missingInstantaneousSetting // MCCB Ii girilmedi
    case needsFuseCurve            // gG: üretici zaman-akım eğrisi gerekli
    case needsLetThrough           // I²t üretici verisi girilmedi
    case missingBreakingCapacity   // cihazın anma kesme kapasitesi girilmedi
    case needsVerifiedMaximum      // doğrulanmış beklenen akım yok
    case estimateExceedsCapacity   // doğrulanmış akım yok ve F1 tahmini Icu/Icn'yi aşıyor
    case outsideMcbScope           // IEC 60898-1 kapsamı dışı (U > 440 V ya da In > 125 A)
    case needsDUpperLimit          // D tipi: Ik1 min 20·In ile 50·In arasında, üretici üst sınırı girilmedi
}

struct ThermalCheck: Equatable {
    let kPhase: Double
    let kPE: Double
    let withstandPhase: Double     // (k·S)², A²s
    let withstandPE: Double
    let verdict: ProtectionVerdict
}

extension BreakerSelectionEngine {
    /// Sözleşmeli açma/erime akımı katsayısı I₂/In
    /// MCB IEC 60898-1 Tablo 7: 1,45 · MCCB IEC 60947-2 Tablo 6: 1,30 × ayar · gG IEC 60269-1
    static func conventionalTrippingFactor(device: ProtectiveDevice, rating: Double) -> Double {
        switch device {
        case .mcbB, .mcbC, .mcbD: return 1.45
        case .mccb: return 1.30
        case .fuseGG:
            if rating <= 4 { return 2.1 }
            if rating < 16 { return 1.9 }
            return 1.6
        }
    }

    /// Kesin ani açmanın garanti edildiği akım Ia (A). IEC 60898-1 Tablo 2: B 5·In, C 10·In, D 20·In (t < 0,1 s).
    /// D: Tablo 7 notu — özel uygulamalarda üst sınır 50·In'e kadar çıkabilir; üretici değeri `dUpperMultiple` ile girilir.
    /// Boşsa tek bir Ia yoktur → nil; karar `disconnectionVerdict` içinde `dTripBand` ile ihtiyatlı verilir (ELC-055).
    /// MCCB: IEC 60947-2 7.2.1.2.4 a) ayar doğruluğu ±%20 → 1,2 × Ii. gG: eğri gerekir → nil.
    static func instantaneousTripCurrent(device: ProtectiveDevice, rating: Double, instantaneousSetting: Double?,
                                         dUpperMultiple: Double? = nil) -> Double? {
        switch device {
        case .mcbB: return 5 * rating
        case .mcbC: return 10 * rating
        case .mcbD: return dUpperMultiple.map { $0 * rating }
        case .mccb: return instantaneousSetting.map { 1.2 * $0 }
        case .fuseGG: return nil
        }
    }

    /// D tipi ani açma üst sınırı: özel D en fazla 50·In (IEC 60898-1 Tablo 7 notu)
    static let specialDMaxMultiple = 50.0
    /// D aralığının alt ucu: Tablo 2 D aralığı 10·In'in ÜZERİNDE başlar; Tablo 7 (d) tam 10·In'de 0,1 s içinde açmamayı
    /// öngörür → 10·In açık sınırdır (ELC-059)
    static let dLowerMultiple = 10.0

    /// Üreticinin bildirebileceği D üst sınırı (× In): 10 < k ≤ 50 (standart D 20·In, özel D 50·In'e kadar)
    static func isValidDUpperMultiple(_ multiple: Double) -> Bool {
        multiple > dLowerMultiple && multiple <= specialDMaxMultiple
    }

    /// "10 × In < Ia ≤ 50 × In (400 A < Ia ≤ 2.000 A)": üretici değeri girilmemiş D tipinin karar bandı
    static func dTripBandText(rating: Double) -> String {
        let band = dTripBand(rating: rating)
        return "\(dLowerMultiple.formatted2) × In < Ia ≤ \(specialDMaxMultiple.formatted2) × In "
            + "(\(band.lowerBound.formatted2) A < Ia ≤ \(band.upperBound.formatted2) A)"
    }

    /// Üretici değeri yokken D tipi Ia'nın sınırları (A); alt uç açık: Ia > lowerBound
    static func dTripBand(rating: Double) -> ClosedRange<Double> {
        dLowerMultiple * rating...specialDMaxMultiple * rating
    }

    /// IEC 60898-1 kapsamı (§1): fazlar arası en fazla 440 V AC, In en fazla 125 A
    static let mcbMaxVoltage = 440.0
    static let mcbMaxRating = 125.0

    /// MCB eşik ve süre değerleri (Tablo 2/7) yalnız IEC 60898-1 kapsamında kullanılabilir
    static func isWithinMcbScope(device: ProtectiveDevice, systemVoltage: Double, rating: Double) -> Bool {
        switch device {
        case .mcbB, .mcbC, .mcbD: return systemVoltage <= mcbMaxVoltage && rating <= mcbMaxRating
        case .mccb, .fuseGG: return true
        }
    }

    /// Ani açma eşiği (IEC 60364-4-41 §411.4.4 için ön koşul): Ia ≤ Ik1 min.
    /// MCB'de Ia akımında t < 0,1 s (IEC 60898-1 Tablo 7) → Tablo 41.1'deki en kısa süre (0,1 s) dahil sağlanır.
    /// Kapsam dışı MCB (systemVoltage = hat gerilimi) → doğrulanamadı; standart değerlerinden yeşil karar çıkarılmaz (ELC-034).
    /// D tipinde üretici üst sınırı girilmediyse `dTripBand` (10·In < Ia ≤ 50·In): Ik1 min ≤ 10·In → sağlanmıyor,
    /// ≥ 50·In → sağlanır, arası → doğrulanamadı (ELC-049 P1, ELC-055, ELC-059). Aralık dışı üretici değeri yok sayılır.
    static func disconnectionVerdict(device: ProtectiveDevice, systemVoltage: Double, rating: Double, instantaneousSetting: Double?,
                                     dUpperMultiple: Double? = nil,
                                     ik1Min: Double, basis: MinimumFaultBasis) -> ProtectionVerdict {
        if device == .fuseGG { return .unverifiable(.needsFuseCurve) }
        guard isWithinMcbScope(device: device, systemVoltage: systemVoltage, rating: rating) else {
            return .unverifiable(.outsideMcbScope)
        }
        let dUpperMultiple = dUpperMultiple.flatMap { isValidDUpperMultiple($0) ? $0 : nil }
        if device == .mcbD, dUpperMultiple == nil {
            guard basis == .calculated else { return .unverifiable(.estimatedMinimum) }
            let band = dTripBand(rating: rating)
            if ik1Min >= band.upperBound { return .satisfied }
            return ik1Min <= band.lowerBound ? .notSatisfied : .unverifiable(.needsDUpperLimit)
        }
        guard let ia = instantaneousTripCurrent(device: device, rating: rating, instantaneousSetting: instantaneousSetting,
                                                dUpperMultiple: dUpperMultiple) else {
            return .unverifiable(.missingInstantaneousSetting)
        }
        guard basis == .calculated else { return .unverifiable(.estimatedMinimum) }
        return ik1Min >= ia ? .satisfied : .notSatisfied
    }

    /// Adyabatik k (IEC 60364-4-43 Tablo 43A; PE aynı kablodaysa IEC 60364-5-54 Tablo A.54.3 ile aynı).
    /// k = 226·√ln(1+(θf−θi)/(234,5+θi)) Cu, 148·√ln(1+(θf−θi)/(228+θi)) Al; θi PVC 70 / XLPE 90 °C,
    /// θf F1 ile aynı (PVC ≤ 300 mm² 160, > 300 mm² 140, XLPE 250 °C).
    static func adiabaticK(material: ConductorMaterial, insulation: InsulationType, section: Double) -> Double {
        switch (material, insulation) {
        case (.copper, .pvc):   return section > 300 ? 103 : 115
        case (.copper, .xlpe):  return 143
        case (.aluminum, .pvc): return section > 300 ? 68 : 76
        case (.aluminum, .xlpe): return 94
        }
    }

    /// k²S² ≥ I²t (IEC 60364-4-43 §434.5.2). I²t yalnız üretici geçirgen enerji verisinden gelir.
    static func thermalCheck(material: ConductorMaterial, insulation: InsulationType,
                             phaseSection: Double, peSection: Double, letThroughI2t: Double?) -> ThermalCheck {
        let kPh = adiabaticK(material: material, insulation: insulation, section: phaseSection)
        let kPe = adiabaticK(material: material, insulation: insulation, section: peSection)
        let wPh = pow(kPh * phaseSection, 2)
        let wPe = pow(kPe * peSection, 2)
        let verdict: ProtectionVerdict
        if let i2t = letThroughI2t {
            verdict = (i2t <= wPh && i2t <= wPe) ? .satisfied : .notSatisfied
        } else {
            verdict = .unverifiable(.needsLetThrough)
        }
        return ThermalCheck(kPhase: kPh, kPE: kPe, withstandPhase: wPh, withstandPE: wPe, verdict: verdict)
    }

    /// Kesme kapasitesi Icu/Icn ≥ beklenen maksimum akım (A). Yalnız doğrulanmış değerle "uygun".
    static func breakingCapacityVerdict(capacity: Double, verifiedMaximum: Double?, estimatedMaximum: Double) -> ProtectionVerdict {
        if let verified = verifiedMaximum {
            return capacity >= verified ? .satisfied : .notSatisfied
        }
        return capacity < estimatedMaximum ? .unverifiable(.estimateExceedsCapacity) : .unverifiable(.needsVerifiedMaximum)
    }
}

import Foundation

struct ShortCircuitEngine {
    /// Toplam empedans: Zk = √(Rk² + Xk²)
    static func totalImpedance(resistance: Double, reactance: Double) -> Double {
        sqrt(resistance * resistance + reactance * reactance)
    }

    /// 3 fazlı kısa devre akımı: Isc = U / (√3 × Zk)
    static func shortCircuitCurrent3Phase(voltage: Double, impedance: Double) -> Double {
        voltage / (sqrt(3.0) * impedance)
    }

    /// 1 fazlı kısa devre akımı: Isc = U / (2 × Zk)
    static func shortCircuitCurrent1Phase(voltage: Double, impedance: Double) -> Double {
        voltage / (2.0 * impedance)
    }

    /// Kablo empedansı: Z = √((R/km × L/1000)² + (X/km × L/1000)²)
    static func cableImpedance(resistancePerKm: Double, reactancePerKm: Double, lengthM: Double) -> Double {
        let r = resistancePerKm * lengthM / 1000.0
        let x = reactancePerKm * lengthM / 1000.0
        return sqrt(r * r + x * x)
    }

    /// Trafo kısa devre empedansı: Zt = (Uk% / 100) × (U² / Sn)
    static func transformerImpedance(ukPercent: Double, secondaryVoltage: Double, nominalPowerVA: Double) -> Double {
        (ukPercent / 100.0) * (secondaryVoltage * secondaryVoltage) / nominalPowerVA
    }

    /// Trafo + kablo toplam empedansı (kompleks toplam):
    /// Zk = √(Rc² + (Zt + Xc)²), Rc = R/km × L/1000, Xc = X/km × L/1000
    /// Dağıtım trafolarında X/R oranı yüksek olduğundan Zt ≈ Xt kabul edilir;
    /// büyüklükleri skaler toplamak Isc'yi olduğundan küçük gösterir (güvensiz yön).
    static func combinedImpedance(transformerImpedance: Double, resistancePerKm: Double, reactancePerKm: Double, lengthM: Double) -> Double {
        let rc = resistancePerKm * lengthM / 1000.0
        let xc = reactancePerKm * lengthM / 1000.0
        let x = transformerImpedance + xc
        return sqrt(rc * rc + x * x)
    }

    /// Darbe kısa devre akımı: ip = κ × √2 × Isc
    static func peakShortCircuitCurrent(rmsCurrent: Double, kappa: Double) -> Double {
        kappa * sqrt(2.0) * rmsCurrent
    }
}

// MARK: - IEC 60909 tabanlı tam hesap (F1)
// Maksimum ve minimum kısa devre akımları ayrı koşullarla hesaplanır:
//   maks: c_max, Sk" maks (boşsa sonsuz şebeke, c_Q 1,10), iletken 20 °C ve en düşük direnç
//         (ρ20/S, IEC 60028 nominal — IEC 60228 tablo üst sınırı Ik'yı düşük gösterir), K_T
//   min:  c_min, Sk" min (c_Q 1,00), iletken IEC 60228 maks R20 ve kısa devre sonu sıcaklığında
//         (ihtiyatlı senaryo), K_T yok
// Faz-toprak arızası bir model tahminidir: Dyn trafo (Z0T ≈ Z1T), PE aynı kabloda,
// nötr-toprak empedansı ihmal → Ik1 = c × U0 / |⅔·ZQ + ZT + Zfaz + ZPE|
// Sk" min girilmezse Ik1 min güvenli bir alt sınır DEĞİLDİR → .estimated olarak işaretlenir;
// koruma kontrolü (F2) böyle bir sonuçtan "uygun" kararı üretmemelidir.

/// Karmaşık empedans (Ω)
struct Impedance: Equatable {
    var r: Double
    var x: Double

    static let zero = Impedance(r: 0, x: 0)
    var magnitude: Double { sqrt(r * r + x * x) }

    static func + (lhs: Impedance, rhs: Impedance) -> Impedance {
        Impedance(r: lhs.r + rhs.r, x: lhs.x + rhs.x)
    }

    static func * (lhs: Double, rhs: Impedance) -> Impedance {
        Impedance(r: lhs * rhs.r, x: lhs * rhs.x)
    }
}

/// AG şebekesinin gerilim toleransı → IEC 60909-0 Tablo 1 gerilim faktörleri (100–1000 V)
enum VoltageTolerance: String, CaseIterable, Hashable {
    case plus6
    case plus10

    var cMax: Double { self == .plus6 ? 1.05 : 1.10 }
    var cMin: Double { self == .plus6 ? 0.95 : 0.90 }

    var title: String {
        switch self {
        case .plus6:  return "±6 %"
        case .plus10: return "±10 %"
        }
    }
}

struct ShortCircuitCable: Equatable {
    var material: ConductorMaterial
    var insulation: InsulationType
    var phaseSection: Double      // mm², IEC 60228 standart kesit
    var peSection: Double         // mm², IEC 60228 standart kesit
    var length: Double            // m
    var reactancePerKm: Double    // Ω/km, iletken başına
}

/// Ik1 min'in dayanağı
enum MinimumFaultBasis: Equatable {
    /// Sk" min verildi; sonuç modelin varsayımları içinde hesaplandı
    case calculated
    /// Sk" min yok; üst şebeke Sk" maks ya da sonsuz alındı → alt sınır değil
    case estimated
}

struct ShortCircuitResult: Equatable {
    let ik3Max: Double            // A
    let peak: Double              // A, üç fazlı arıza
    let kappa: Double
    let ik1Max: Double            // A
    let ik1Min: Double            // A
    let minimumBasis: MinimumFaultBasis
    let impedance3Max: Impedance  // Ω, faz başına (maks koşul)
    let loopImpedanceMin: Impedance // Ω, faz-PE çevrimi (min koşul, sıcak iletken)
    let cMax: Double
    let cMin: Double
    let transformerCorrection: Double // K_T
    let endTemperaturePhase: Double? // °C, kablo varsa
    let endTemperaturePE: Double?    // °C, kablo varsa
}

extension ShortCircuitEngine {
    /// IEC 60909-0 Tablo 1 yalnız AG (100–1000 V) için kullanılır
    static let lowVoltageRange: ClosedRange<Double> = 100...1000

    /// IEC 60228 sınıf 2 (çok telli) iletkenlerin 20 °C maksimum DC direnci, Ω/km
    private static let copperR20: [Double: Double] = [
        1.5: 12.1, 2.5: 7.41, 4: 4.61, 6: 3.08, 10: 1.83, 16: 1.15, 25: 0.727,
        35: 0.524, 50: 0.387, 70: 0.268, 95: 0.193, 120: 0.153, 150: 0.124,
        185: 0.0991, 240: 0.0754, 300: 0.0601, 400: 0.0470, 500: 0.0366, 630: 0.0283
    ]
    private static let aluminumR20: [Double: Double] = [
        10: 3.08, 16: 1.91, 25: 1.20, 35: 0.868, 50: 0.641, 70: 0.443, 95: 0.320,
        120: 0.253, 150: 0.206, 185: 0.164, 240: 0.125, 300: 0.100, 400: 0.0778,
        500: 0.0605, 630: 0.0469
    ]

    /// Standart kesit değilse nil
    static func resistance20PerKm(material: ConductorMaterial, section: Double) -> Double? {
        (material == .copper ? copperR20 : aluminumR20)[section]
    }

    static func standardSections(material: ConductorMaterial) -> [Double] {
        (material == .copper ? copperR20 : aluminumR20).keys.sorted()
    }

    /// IEC 60028 / 60889 nominal özdirenç (Ω·mm²/m, 20 °C): Cu 1/58, Al 1/35,38.
    /// Fiziksel alt sınır değildir (ör. %101 IACS bakır daha düşük direnç verir).
    static func nominalResistivity20(material: ConductorMaterial) -> Double {
        material == .copper ? 0.017241 : 0.028264
    }

    /// Maksimum akım senaryosu için nominal direnç tahmini: R = ρ20 × L / S.
    /// Ik3max bu nedenle doğrulanmış üst sınır DEĞİL, model tahminidir (F2: Icu/Icn kararı verilmez).
    static func nominalResistance20(material: ConductorMaterial, section: Double, length: Double) -> Double {
        nominalResistivity20(material: material) * length / section
    }

    /// Üst şebekenin c_Q katsayısı (IEC 60909, OG tarafı): maks 1,10, min 1,00
    static let networkCMax = 1.10
    static let networkCMin = 1.00

    /// IEC 60909: üst şebeke empedansı AG tarafına indirgenmiş, Z = c_Q·U²/Sk"; X = 0,995 Z, R = 0,1 X
    static func networkImpedance(shortCircuitPowerMVA: Double, voltage: Double, cQ: Double = networkCMax) -> Impedance {
        let z = cQ * voltage * voltage / (shortCircuitPowerMVA * 1_000_000)
        let x = 0.995 * z
        return Impedance(r: 0.1 * x, x: x)
    }

    /// Pk ≥ uk·S olursa R ≥ Z olur (fiziksel değil). Girdi doğrulaması için üst sınır, kW
    static func maximumLoadLossKW(ukPercent: Double, powerKVA: Double) -> Double {
        ukPercent / 100 * powerKVA
    }

    /// Trafo empedansı: Z = uk·U²/S, R = Pk·U²/S² (Pk verilmezse R = 0). Pk < uk·S olmalı.
    static func transformerImpedance(ukPercent: Double, loadLossKW: Double?, voltage: Double, powerKVA: Double) -> Impedance {
        let s = powerKVA * 1000
        let z = ukPercent / 100 * voltage * voltage / s
        let r = (loadLossKW ?? 0) * 1000 * voltage * voltage / (s * s)
        return Impedance(r: r, x: sqrt(max(z * z - r * r, 0)))
    }

    /// IEC 60909-0 trafo düzeltme katsayısı: K_T = 0,95 × c_max / (1 + 0,6 × x_T)
    static func transformerCorrectionFactor(cMax: Double, reactancePerUnit: Double) -> Double {
        0.95 * cMax / (1 + 0.6 * reactancePerUnit)
    }

    /// IEC 60364-4-43 Tablo 43A ısıl son sıcaklık (PVC ≤ 300 mm²: 160 °C, PVC > 300 mm²: 140 °C, XLPE/EPR: 250 °C).
    /// Arızanın sonunda bu sıcaklığa ulaşıldığını varsaymak ihtiyatlı (düşük Ik1 min) senaryodur.
    static func shortCircuitEndTemperature(insulation: InsulationType, section: Double) -> Double {
        switch insulation {
        case .pvc:  return section > 300 ? 140 : 160
        case .xlpe: return 250
        }
    }

    /// İletken direnci: R(θ) = R20(IEC 60228) × L/1000 × (1 + 0,004 × (θ − 20))  — IEC 60909
    static func conductorResistance(material: ConductorMaterial, section: Double, length: Double, temperature: Double) -> Double? {
        guard let r20 = resistance20PerKm(material: material, section: section) else { return nil }
        return r20 * length / 1000 * (1 + 0.004 * (temperature - 20))
    }

    /// IEC 60909: κ = 1,02 + 0,98 × e^(−3R/X)
    static func peakFactor(_ z: Impedance) -> Double {
        guard z.x > 0 else { return 1.02 }
        return 1.02 + 0.98 * exp(-3 * z.r / z.x)
    }

    /// Geçersiz girdide (AG dışı gerilim, fiziksel olmayan Pk, standart dışı kesit) nil döner
    static func calculate(
        voltage: Double,
        transformerKVA: Double,
        ukPercent: Double,
        loadLossKW: Double?,
        networkMVAMax: Double?,
        networkMVAMin: Double?,
        tolerance: VoltageTolerance,
        cable: ShortCircuitCable?
    ) -> ShortCircuitResult? {
        let inputs = [voltage, transformerKVA, ukPercent, loadLossKW, networkMVAMax, networkMVAMin,
                      cable?.phaseSection, cable?.peSection, cable?.length, cable?.reactancePerKm].compactMap { $0 }
        guard inputs.allSatisfy(\.isFinite),
              lowVoltageRange.contains(voltage), transformerKVA > 0,
              ukPercent > 0, ukPercent < 100 else { return nil }
        if let pk = loadLossKW {
            guard pk > 0, pk < maximumLoadLossKW(ukPercent: ukPercent, powerKVA: transformerKVA) else { return nil }
        }
        if let sk = networkMVAMax, sk <= 0 { return nil }
        if let sk = networkMVAMin, sk <= 0 { return nil }
        if let max = networkMVAMax, let min = networkMVAMin, min > max { return nil }

        let u0 = voltage / sqrt(3.0)
        let zqMax = networkMVAMax.map { networkImpedance(shortCircuitPowerMVA: $0, voltage: voltage, cQ: networkCMax) } ?? .zero
        // Sk" min yoksa en zayıf bilinen kaynak Sk" maks'tır; sonuç tahmin olarak işaretlenir
        let zqMin = (networkMVAMin ?? networkMVAMax).map { networkImpedance(shortCircuitPowerMVA: $0, voltage: voltage, cQ: networkCMin) } ?? .zero
        let zt = transformerImpedance(ukPercent: ukPercent, loadLossKW: loadLossKW, voltage: voltage, powerKVA: transformerKVA)
        let xtPerUnit = zt.x / (voltage * voltage / (transformerKVA * 1000))
        let kt = transformerCorrectionFactor(cMax: tolerance.cMax, reactancePerUnit: xtPerUnit)

        var phaseCold = Impedance.zero, peCold = Impedance.zero
        var phaseHot = Impedance.zero, peHot = Impedance.zero
        var thetaPhase: Double?, thetaPE: Double?
        if let cable {
            let m = cable.material
            guard cable.length > 0, cable.reactancePerKm >= 0,
                  let rPhMax20 = conductorResistance(material: m, section: cable.phaseSection, length: cable.length, temperature: 20),
                  let rPeMax20 = conductorResistance(material: m, section: cable.peSection, length: cable.length, temperature: 20)
            else { return nil }
            let tPh = shortCircuitEndTemperature(insulation: cable.insulation, section: cable.phaseSection)
            let tPe = shortCircuitEndTemperature(insulation: cable.insulation, section: cable.peSection)
            let x = cable.reactancePerKm * cable.length / 1000
            thetaPhase = tPh
            thetaPE = tPe
            phaseCold = Impedance(r: nominalResistance20(material: m, section: cable.phaseSection, length: cable.length), x: x)
            peCold = Impedance(r: nominalResistance20(material: m, section: cable.peSection, length: cable.length), x: x)
            phaseHot = Impedance(r: rPhMax20 * (1 + 0.004 * (tPh - 20)), x: x)
            peHot = Impedance(r: rPeMax20 * (1 + 0.004 * (tPe - 20)), x: x)
        }

        let ztk = kt * zt
        let z3Max = zqMax + ztk + phaseCold
        let ik3Max = tolerance.cMax * voltage / (sqrt(3.0) * z3Max.magnitude)
        let kappa = peakFactor(z3Max)

        let loopMax = (2.0 / 3.0) * zqMax + ztk + phaseCold + peCold
        let loopMin = (2.0 / 3.0) * zqMin + zt + phaseHot + peHot

        let ik1Max = tolerance.cMax * u0 / loopMax.magnitude
        let ik1Min = tolerance.cMin * u0 / loopMin.magnitude
        let peak = kappa * sqrt(2.0) * ik3Max
        // Taşan/aşırı girdiler sonsuz ya da sıfır sonuç üretmesin; F2 yalnız sonlu pozitif değerle çalışır
        guard [ik3Max, ik1Max, ik1Min, peak].allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }

        return ShortCircuitResult(
            ik3Max: ik3Max,
            peak: peak,
            kappa: kappa,
            ik1Max: ik1Max,
            ik1Min: ik1Min,
            minimumBasis: networkMVAMin == nil ? .estimated : .calculated,
            impedance3Max: z3Max,
            loopImpedanceMin: loopMin,
            cMax: tolerance.cMax,
            cMin: tolerance.cMin,
            transformerCorrection: kt,
            endTemperaturePhase: thetaPhase,
            endTemperaturePE: thetaPE
        )
    }
}

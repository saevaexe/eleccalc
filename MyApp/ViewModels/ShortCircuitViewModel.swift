import Foundation
import SwiftData

/// F2: kontrol edilecek koruma cihazı ("Yok" = kontrol yapılmaz)
enum ProtectionDeviceChoice: String, CaseIterable, Hashable {
    case none, mcbB, mcbC, mcbD, mccb, fuseGG

    var device: ProtectiveDevice? {
        switch self {
        case .none:   return nil
        case .mcbB:   return .mcbB
        case .mcbC:   return .mcbC
        case .mcbD:   return .mcbD
        case .mccb:   return .mccb
        case .fuseGG: return .fuseGG
        }
    }

    var title: String {
        switch self {
        case .none:   return String(localized: "sc.device.none")
        case .mcbB:   return "B"
        case .mcbC:   return "C"
        case .mcbD:   return "D"
        case .mccb:   return "MCCB"
        case .fuseGG: return "gG"
        }
    }
}

struct ProtectionCheckResult {
    let device: ProtectiveDevice
    let rating: Double
    let tripCurrent: Double?          // Ia (A)
    let disconnection: ProtectionVerdict
    let thermal: ThermalCheck?        // kablo girilmediyse nil
    let breakingCapacity: Double?     // Icu/Icn ya da gG anma kesme kapasitesi (A)
    let originIk3Max: Double          // cihazın takıldığı nokta (kablo başı) Ik3 maks tahmini
    let verifiedMaximum: Double?      // kullanıcının girdiği doğrulanmış beklenen akım (A); kesme kararının dayanağı
    let breaking: ProtectionVerdict?
}

@Observable
final class ShortCircuitViewModel {
    var systemVoltageText: String = "400" { didSet { invalidateResult() } }
    var tolerance: VoltageTolerance = .plus10 { didSet { invalidateResult() } }
    var transformerPowerText: String = "" { didSet { invalidateResult() } }
    var ukPercentText: String = "4" { didSet { invalidateResult() } }
    var loadLossText: String = "" { didSet { invalidateResult() } }
    var networkMaxText: String = "" { didSet { invalidateResult() } }
    var networkMinText: String = "" { didSet { invalidateResult() } }

    var material: ConductorMaterial = .copper { didSet { invalidateResult() } }
    var insulation: InsulationType = .xlpe { didSet { invalidateResult() } }
    var phaseSectionText: String = "" { didSet { invalidateResult() } }
    var peSectionText: String = "" { didSet { invalidateResult() } }
    var cableReactancePerKmText: String = "0,08" { didSet { invalidateResult() } }
    var cableLengthText: String = "" { didSet { invalidateResult() } }

    // F2 koruma kontrolü (isteğe bağlı)
    var deviceChoice: ProtectionDeviceChoice = .none { didSet { invalidateResult() } }
    var ratingText: String = "" { didSet { invalidateResult() } }
    var instantaneousSettingText: String = "" { didSet { invalidateResult() } }
    var dUpperMultipleText: String = "" { didSet { invalidateResult() } }
    var breakingCapacityText: String = "" { didSet { invalidateResult() } }
    var verifiedMaximumText: String = "" { didSet { invalidateResult() } }
    var letThroughText: String = "" { didSet { invalidateResult() } }

    var result: ShortCircuitResult?
    var protection: ProtectionCheckResult?
    var hasCalculated: Bool = false

    init() {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("shortCircuitDemo") {
            transformerPowerText = "630"
            ukPercentText = "6"
            loadLossText = "6,5"
            networkMaxText = "500"
            networkMinText = "250"
            phaseSectionText = "95"
            peSectionText = "50"
            cableLengthText = "50"
            tolerance = .plus6
            deviceChoice = .mcbC
            ratingText = "63"
            breakingCapacityText = "25"
            verifiedMaximumText = "18"
            letThroughText = "120000"
            calculate()
        }
#endif
    }

    // MARK: - Girdi doğrulama

    private var voltage: Double? {
        guard let v = positive(systemVoltageText), ShortCircuitEngine.lowVoltageRange.contains(v) else { return nil }
        return v
    }
    private var transformerKVA: Double? { positive(transformerPowerText) }

    private var ukPercent: Double? {
        guard let uk = positive(ukPercentText), uk < 100 else { return nil }
        return uk
    }

    private func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// İsteğe bağlı alanlar: boşsa .some(nil) (geçerli), doluysa pozitif olmalı
    private func optionalPositive(_ text: String) -> Double?? {
        if isBlank(text) { return .some(nil) }
        guard let value = positive(text) else { return nil }
        return .some(value)
    }

    var isVoltageValid: Bool { isBlank(systemVoltageText) || voltage != nil }

    /// Pk < uk·S olmalı (aksi halde trafo direnci empedansından büyük olur)
    private var loadLoss: Double?? {
        guard let value = optionalPositive(loadLossText) else { return nil }
        guard let pk = value else { return .some(nil) }
        if let uk = ukPercent, let s = transformerKVA,
           pk >= ShortCircuitEngine.maximumLoadLossKW(ukPercent: uk, powerKVA: s) { return nil }
        return .some(pk)
    }
    var isLoadLossValid: Bool { loadLoss != nil }

    private var networkMax: Double?? { optionalPositive(networkMaxText) }

    /// Sk" min ≤ Sk" maks olmalı
    private var networkMin: Double?? {
        guard let value = optionalPositive(networkMinText) else { return nil }
        if let min = value, let max = networkMax ?? nil, min > max { return nil }
        return value
    }
    var isNetworkMaxValid: Bool { networkMax != nil }
    var isNetworkMinValid: Bool { networkMin != nil }

    private var hasCableInput: Bool {
        ![phaseSectionText, peSectionText, cableLengthText].allSatisfy(isBlank)
    }

    private func standardSection(_ text: String) -> Double? {
        guard let s = positive(text),
              ShortCircuitEngine.resistance20PerKm(material: material, section: s) != nil else { return nil }
        return s
    }
    var isPhaseSectionValid: Bool { isBlank(phaseSectionText) || standardSection(phaseSectionText) != nil }
    var isPeSectionValid: Bool { isBlank(peSectionText) || standardSection(peSectionText) != nil }

    /// Kablo bölümü tamamen boşsa .some(nil); bir alanı doluysa faz kesiti ve uzunluk zorunlu
    private var cable: ShortCircuitCable?? {
        guard hasCableInput else { return .some(nil) }
        guard let phase = standardSection(phaseSectionText),
              let length = positive(cableLengthText),
              let x = Double(localizedInput: cableReactancePerKmText), x >= 0 else { return nil }
        var pe = phase
        if !isBlank(peSectionText) {
            guard let value = standardSection(peSectionText) else { return nil }
            pe = value
        }
        return .some(ShortCircuitCable(
            material: material, insulation: insulation,
            phaseSection: phase, peSection: pe,
            length: length, reactancePerKm: x
        ))
    }

    /// Kablo alanlarından biri dolu ama bölüm eksik/hatalı → kullanıcıya gösterilecek ipucu
    var isCableIncomplete: Bool { hasCableInput && cable == nil }

    var isProtectionActive: Bool { deviceChoice != .none }
    private var rating: Double? { positive(ratingText) }
    var isRatingValid: Bool { isBlank(ratingText) || rating != nil }
    private var instantaneousSetting: Double?? { optionalPositive(instantaneousSettingText) }
    /// Ii yalnız MCCB seçiliyken doğrulanır (gizli alan hesabı engellemesin)
    var isInstantaneousSettingValid: Bool { deviceChoice != .mccb || instantaneousSetting != nil }
    /// D tipi üretici ani açma üst sınırı (× In); boş = bilinmiyor
    private var dUpperMultiple: Double?? {
        guard let value = optionalPositive(dUpperMultipleText) else { return nil }
        guard let multiple = value else { return .some(nil) }
        return BreakerSelectionEngine.isValidDUpperMultiple(multiple) ? .some(multiple) : nil
    }
    var isDUpperMultipleValid: Bool { deviceChoice != .mcbD || dUpperMultiple != nil }
    private var breakingCapacity: Double?? { optionalPositive(breakingCapacityText) }
    var isBreakingCapacityValid: Bool { breakingCapacity != nil }
    private var verifiedMaximum: Double?? { optionalPositive(verifiedMaximumText) }
    var isVerifiedMaximumValid: Bool { verifiedMaximum != nil }
    private var letThrough: Double?? { optionalPositive(letThroughText) }
    var isLetThroughValid: Bool { letThrough != nil }

    private var isProtectionInputValid: Bool {
        guard isProtectionActive else { return true }
        return rating != nil && isInstantaneousSettingValid && isDUpperMultipleValid && isBreakingCapacityValid
            && isVerifiedMaximumValid && isLetThroughValid
    }

    var canCalculate: Bool {
        voltage != nil && transformerKVA != nil && ukPercent != nil
            && isLoadLossValid && isNetworkMaxValid && isNetworkMinValid && cable != nil
            && isProtectionInputValid
    }

    func calculate() {
        guard let voltage, let transformerKVA, let ukPercent,
              let loadLoss, let networkMax, let networkMin, let cable else { return }

        result = ShortCircuitEngine.calculate(
            voltage: voltage, transformerKVA: transformerKVA, ukPercent: ukPercent,
            loadLossKW: loadLoss, networkMVAMax: networkMax, networkMVAMin: networkMin,
            tolerance: tolerance, cable: cable
        )
        protection = result.flatMap { checkProtection($0, cable: cable) }
        hasCalculated = true
    }

    private func checkProtection(_ result: ShortCircuitResult, cable: ShortCircuitCable?) -> ProtectionCheckResult? {
        guard let device = deviceChoice.device, let rating,
              let capacityKA = breakingCapacity,
              let verifiedKA = verifiedMaximum, let i2t = letThrough else { return nil }
        var usedSetting: Double?
        if device == .mccb {
            guard let setting = instantaneousSetting else { return nil }
            usedSetting = setting
        }
        var usedDMultiple: Double?
        if device == .mcbD {
            guard let multiple = dUpperMultiple else { return nil }
            usedDMultiple = multiple
        }
        // Kesme kapasitesi cihazın takıldığı noktadaki akımla karşılaştırılır: kablo başı = kablosuz hesap
        guard let voltage, let transformerKVA, let ukPercent, let loadLoss, let networkMax, let networkMin,
              let origin = cable == nil ? result : ShortCircuitEngine.calculate(
                voltage: voltage, transformerKVA: transformerKVA, ukPercent: ukPercent,
                loadLossKW: loadLoss, networkMVAMax: networkMax, networkMVAMin: networkMin,
                tolerance: tolerance, cable: nil
              ) else { return nil }
        let thermal = cable.map {
            BreakerSelectionEngine.thermalCheck(
                material: $0.material, insulation: $0.insulation,
                phaseSection: $0.phaseSection, peSection: $0.peSection, letThroughI2t: i2t
            )
        }
        let capacity = capacityKA.map { $0 * 1000 }
        return ProtectionCheckResult(
            device: device,
            rating: rating,
            // Kapsam dışı MCB'de IEC 60898-1 eşiği gösterilmez (ELC-034)
            tripCurrent: BreakerSelectionEngine.isWithinMcbScope(device: device, systemVoltage: voltage, rating: rating)
                ? BreakerSelectionEngine.instantaneousTripCurrent(device: device, rating: rating, instantaneousSetting: usedSetting,
                                                                 dUpperMultiple: usedDMultiple)
                : nil,
            disconnection: BreakerSelectionEngine.disconnectionVerdict(
                device: device, systemVoltage: voltage, rating: rating, instantaneousSetting: usedSetting,
                dUpperMultiple: usedDMultiple, ik1Min: result.ik1Min, basis: result.minimumBasis
            ),
            thermal: thermal,
            breakingCapacity: capacity,
            originIk3Max: origin.ik3Max,
            verifiedMaximum: verifiedKA.map { $0 * 1000 },
            breaking: capacity.map {
                BreakerSelectionEngine.breakingCapacityVerdict(
                    capacity: $0, verifiedMaximum: verifiedKA.map { $0 * 1000 }, estimatedMaximum: origin.ik3Max
                )
            }
        )
    }

    /// Girdi değişince eski sonuç ekranda kalmasın
    func invalidateResult() {
        result = nil
        protection = nil
        hasCalculated = false
    }

    func saveToHistory(modelContext: ModelContext) {
        guard let result else { return }
        var input = "U=\(systemVoltageText)V, S=\(transformerPowerText)kVA, uk=\(ukPercentText)%"
        if !isBlank(cableLengthText) {
            let pe = isBlank(peSectionText) ? phaseSectionText : peSectionText
            input += ", \(material.title) \(phaseSectionText)/\(pe)mm² L=\(cableLengthText)m"
        }
        let minMark = result.minimumBasis == .estimated ? "≈" : ""
        let record = CalculationRecord(
            category: .shortCircuit,
            title: String(localized: "category.shortCircuit"),
            inputSummary: input,
            resultSummary: "Ik3max ≈ \((result.ik3Max / 1000).formatted2) kA, Ik1min \(minMark)= \((result.ik1Min / 1000).formatted2) kA" + protectionSummary
        )
        modelContext.insert(record)
    }

    /// Geçmiş için kısa koruma özeti: ✓ uygun, ✗ sağlanmıyor, ? doğrulanamadı
    private var protectionSummary: String {
        guard let protection else { return "" }
        func mark(_ v: ProtectionVerdict) -> String {
            switch v {
            case .satisfied: return "✓"
            case .notSatisfied: return "✗"
            case .unverifiable: return "?"
            }
        }
        return ", \(deviceChoice.title) \(ratingText) A: Ia \(mark(protection.disconnection))"
    }

    func clear() {
        systemVoltageText = "400"
        tolerance = .plus10
        transformerPowerText = ""
        ukPercentText = "4"
        loadLossText = ""
        networkMaxText = ""
        networkMinText = ""
        material = .copper
        insulation = .xlpe
        phaseSectionText = ""
        peSectionText = ""
        cableReactancePerKmText = "0,08"
        cableLengthText = ""
        deviceChoice = .none
        ratingText = ""
        instantaneousSettingText = ""
        dUpperMultipleText = ""
        breakingCapacityText = ""
        verifiedMaximumText = ""
        letThroughText = ""
        invalidateResult()
    }

    private func positive(_ text: String) -> Double? {
        guard let value = Double(localizedInput: text), value > 0 else { return nil }
        return value
    }
}

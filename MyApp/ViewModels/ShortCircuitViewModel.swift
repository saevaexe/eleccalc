import Foundation
import SwiftData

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

    var result: ShortCircuitResult?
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

    var canCalculate: Bool {
        voltage != nil && transformerKVA != nil && ukPercent != nil
            && isLoadLossValid && isNetworkMaxValid && isNetworkMinValid && cable != nil
    }

    func calculate() {
        guard let voltage, let transformerKVA, let ukPercent,
              let loadLoss, let networkMax, let networkMin, let cable else { return }

        result = ShortCircuitEngine.calculate(
            voltage: voltage, transformerKVA: transformerKVA, ukPercent: ukPercent,
            loadLossKW: loadLoss, networkMVAMax: networkMax, networkMVAMin: networkMin,
            tolerance: tolerance, cable: cable
        )
        hasCalculated = true
    }

    /// Girdi değişince eski sonuç ekranda kalmasın
    func invalidateResult() {
        result = nil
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
            resultSummary: "Ik3max ≈ \((result.ik3Max / 1000).formatted2) kA, Ik1min \(minMark)= \((result.ik1Min / 1000).formatted2) kA"
        )
        modelContext.insert(record)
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
        invalidateResult()
    }

    private func positive(_ text: String) -> Double? {
        guard let value = Double(localizedInput: text), value > 0 else { return nil }
        return value
    }
}

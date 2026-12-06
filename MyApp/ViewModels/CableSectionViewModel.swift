import Foundation
import SwiftData

enum CableSectionInputMode: String, CaseIterable, Hashable {
    case current
    case power

    var title: String {
        switch self {
        case .current: return String(localized: "field.current")
        case .power:   return String(localized: "cable.input.power")
        }
    }
}

@Observable
final class CableSectionViewModel {
    var inputMode: CableSectionInputMode = .current { didSet { invalidateResult() } }
    var currentText: String = "" { didSet { invalidateResult() } }
    var powerText: String = "" { didSet { invalidateResult() } }
    var powerUnit: PowerInputUnit = .kW { didSet { invalidateResult() } }
    var powerFactorText: String = "0,85" { didSet { invalidateResult() } }
    var reactancePerKmText: String = "0,08" { didSet { invalidateResult() } }
    var lengthText: String = "" { didSet { invalidateResult() } }
    var voltageText: String = "230" { didSet { invalidateResult() } }
    var maxDropPercentText: String = "3" { didSet { invalidateResult() } }
    var material: ConductorMaterial = .copper { didSet { invalidateResult() } }
    var phaseConfig: PhaseConfiguration = .singlePhase { didSet { invalidateResult() } }
    var insulation: InsulationType = .xlpe { didSet { invalidateResult() } }
    var installMethod: InstallMethod = .air {
        didSet {
            // Referans sıcaklık: havada 30 °C, toprakta 20 °C — kullanıcı değiştirmediyse varsayılanı izle
            let previousReference = oldValue == .underground ? 20.0 : 30.0
            if parseDouble(ambientTempText) == previousReference {
                ambientTempText = installMethod == .underground ? "20" : "30"
            }
            invalidateResult()
        }
    }
    var ambientTempText: String = "30" { didSet { invalidateResult() } }
    var circuitCountText: String = "1" { didSet { invalidateResult() } }

    var designCurrent: Double?
    var sizing: CableSizingResult?
    var hasCalculated: Bool = false

    var recommendedSection: Double? { sizing?.section }

    init() {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("cableSection") {
            currentText = "125"
            lengthText = "42"
            voltageText = "400"
            maxDropPercentText = "3"
            phaseConfig = .threePhase
            calculate()
        }
        if ProcessInfo.processInfo.arguments.contains("cableSectionPower") {
            // Müşteri vakası (ELC-001): 2 MVA, 400 V, 30 m, %2
            inputMode = .power
            powerUnit = .MVA
            powerText = "2"
            lengthText = "30"
            voltageText = "400"
            maxDropPercentText = "2"
            phaseConfig = .threePhase
            calculate()
        }
#endif
    }

    /// Akım doğrudan girilir ya da güçten (kW/kVA/MW/MVA) hesaplanır
    private var inputCurrent: Double? {
        switch inputMode {
        case .current:
            guard let i = parseDouble(currentText), i > 0 else { return nil }
            return i
        case .power:
            guard let p = parseDouble(powerText), p > 0,
                  let v = parseDouble(voltageText), v > 0 else { return nil }
            var pf = 1.0
            if powerUnit.isActivePower {
                guard let value = powerFactor else { return nil }
                pf = value
            }
            let current = PowerEngine.current(
                power: p, unit: powerUnit, voltage: v, powerFactor: pf,
                isThreePhase: phaseConfig == .threePhase
            )
            return current.isFinite && current > 0 ? current : nil
        }
    }

    /// cosφ (0 < cosφ ≤ 1): kW/MW → akım ve gerilim düşümü (IEC 60364-5-52 Ek G)
    var powerFactor: Double? {
        guard let value = parseDouble(powerFactorText), value > 0, value <= 1 else { return nil }
        return value
    }
    /// Kablo reaktansı x (Ω/km), Ek G varsayılanı 0,08
    var reactancePerKm: Double? {
        guard let value = parseDouble(reactancePerKmText), value.isFinite, value >= 0 else { return nil }
        return value
    }
    var isPowerFactorValid: Bool { powerFactor != nil }
    var isReactanceValid: Bool { reactancePerKm != nil }

    var ambientTemp: Int? {
        let range = CableAmpacityEngine.sizingTemperatureRange
        guard let temperature = parseDouble(ambientTempText),
              (Double(range.lowerBound)...Double(range.upperBound)).contains(temperature) else { return nil }
        return Int(temperature.rounded(.up))
    }

    var circuitCount: Int? {
        guard let value = parseDouble(circuitCountText),
              let count = Int(exactly: value),
              CableAmpacityEngine.sizingCircuitRange.contains(count) else { return nil }
        return count
    }

    var canCalculate: Bool {
        guard inputCurrent != nil,
              let l = parseDouble(lengthText), l > 0,
              let v = parseDouble(voltageText), v > 0,
              let d = parseDouble(maxDropPercentText), d > 0,
              ambientTemp != nil, circuitCount != nil,
              powerFactor != nil, reactancePerKm != nil else { return false }
        return true
    }

    func calculate() {
        guard let current = inputCurrent,
              let length = parseDouble(lengthText), length > 0,
              let voltage = parseDouble(voltageText), voltage > 0,
              let maxDrop = parseDouble(maxDropPercentText), maxDrop > 0,
              let temp = ambientTemp, let circuits = circuitCount,
              let powerFactor, let reactancePerKm else { return }

        designCurrent = current
        sizing = CableSectionEngine.size(
            current: current, length: length, voltage: voltage, maxDropPercent: maxDrop,
            material: material, phaseConfig: phaseConfig,
            insulation: insulation, method: installMethod,
            ambientTemp: temp, circuitCount: circuits,
            powerFactor: powerFactor, reactancePerKm: reactancePerKm
        )
        hasCalculated = true
    }

    /// "240" ya da paralelse "2 × 240"
    var sectionDisplay: String? {
        guard let sizing else { return nil }
        return sizing.parallelCount > 1
            ? "\(sizing.parallelCount) × \(sizing.section.formatted2)"
            : sizing.section.formatted2
    }

    func saveToHistory(modelContext: ModelContext) {
        guard let sectionDisplay, let current = designCurrent else { return }
        let source = inputMode == .power ? "\(powerText) \(powerUnit.title) → " : ""
        let record = CalculationRecord(
            category: .cableSection,
            title: String(localized: "category.cableSection"),
            inputSummary: "\(source)I=\(current.formatted2)A, L=\(lengthText)m, \(material.title) \(insulation.title), \(installMethod.title)",
            resultSummary: "\(sectionDisplay) mm²"
        )
        modelContext.insert(record)
    }

    func clear() {
        currentText = ""
        powerText = ""
        powerFactorText = "0,85"
        reactancePerKmText = "0,08"
        lengthText = ""
        voltageText = "230"
        maxDropPercentText = "3"
        insulation = .xlpe
        installMethod = .air
        ambientTempText = "30"
        circuitCountText = "1"
    }

    private func invalidateResult() {
        designCurrent = nil
        sizing = nil
        hasCalculated = false
    }

    private func parseDouble(_ text: String) -> Double? {
        Double(localizedInput: text)
    }
}

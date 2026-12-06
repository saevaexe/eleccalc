import Foundation
import SwiftData

@Observable
final class VoltageDropViewModel {
    var currentText: String = "" { didSet { invalidateResult() } }
    var lengthText: String = "" { didSet { invalidateResult() } }
    var crossSectionText: String = "" { didSet { invalidateResult() } }
    var voltageText: String = "230" { didSet { invalidateResult() } }
    var powerFactorText: String = "0,85" { didSet { invalidateResult() } }
    var reactancePerKmText: String = "0,08" { didSet { invalidateResult() } }
    var material: ConductorMaterial = .copper { didSet { invalidateResult() } }
    var phaseConfig: PhaseConfiguration = .singlePhase { didSet { invalidateResult() } }

    var voltageDrop: Double?
    var voltageDropPercent: Double?
    var hasCalculated: Bool = false

    init() {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("voltageDrop") {
            currentText = "80"
            lengthText = "65"
            crossSectionText = "35"
            voltageText = "400"
            phaseConfig = .threePhase
            calculate()
        }
#endif
    }

    /// cosφ: 0 < cosφ ≤ 1
    private var powerFactor: Double? {
        guard let pf = parseDouble(powerFactorText), pf > 0, pf <= 1 else { return nil }
        return pf
    }
    /// Kablo reaktansı x (Ω/km), IEC 60364-5-52 Ek G varsayılanı 0,08
    private var reactancePerKm: Double? {
        guard let x = parseDouble(reactancePerKmText), x >= 0, x.isFinite else { return nil }
        return x
    }
    var isPowerFactorValid: Bool { powerFactor != nil }
    var isReactanceValid: Bool { reactancePerKm != nil }

    var canCalculate: Bool {
        parseDouble(currentText) != nil &&
        parseDouble(lengthText) != nil &&
        parseDouble(crossSectionText) != nil &&
        parseDouble(voltageText) != nil &&
        powerFactor != nil && reactancePerKm != nil
    }

    func calculate() {
        guard let current = parseDouble(currentText),
              let length = parseDouble(lengthText),
              let section = parseDouble(crossSectionText),
              let voltage = parseDouble(voltageText),
              let powerFactor, let reactancePerKm,
              section > 0 else { return }

        voltageDrop = VoltageDropEngine.voltageDrop(
            current: current, length: length, crossSection: section,
            material: material, phaseConfig: phaseConfig,
            powerFactor: powerFactor, reactancePerKm: reactancePerKm
        )
        voltageDropPercent = VoltageDropEngine.voltageDropPercent(
            voltageDrop: voltageDrop!, systemVoltage: voltage
        )
        hasCalculated = true
    }

    func saveToHistory(modelContext: ModelContext) {
        guard let drop = voltageDrop, let percent = voltageDropPercent else { return }
        let record = CalculationRecord(
            category: .voltageDrop,
            title: String(localized: "category.voltageDrop"),
            inputSummary: "I=\(currentText)A, L=\(lengthText)m, S=\(crossSectionText)mm², cosφ=\(powerFactorText)",
            resultSummary: "ΔV = \(drop.formatted2) V (\(percent.formattedPercent()))"
        )
        modelContext.insert(record)
    }

    /// Girdi değişince eski sonuç ve kopyalama/paylaşma kartı ekranda kalmasın
    func invalidateResult() {
        voltageDrop = nil
        voltageDropPercent = nil
        hasCalculated = false
    }

    func clear() {
        currentText = ""
        lengthText = ""
        crossSectionText = ""
        voltageText = "230"
        powerFactorText = "0,85"
        reactancePerKmText = "0,08"
        voltageDrop = nil
        voltageDropPercent = nil
        hasCalculated = false
    }

    private func parseDouble(_ text: String) -> Double? {
        Double(localizedInput: text)
    }
}

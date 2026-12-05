import Foundation
import SwiftData

enum PowerSolveFor: String, CaseIterable, Hashable {
    case current
    case apparentPower
    case activePower
    case reactivePower
    case powerFactor
    case fromKVA

    var title: String {
        switch self {
        case .current:        return String(localized: "power.currentFromPower")
        case .apparentPower:  return String(localized: "power.apparent")
        case .activePower:    return String(localized: "power.active")
        case .reactivePower:  return String(localized: "power.reactive")
        case .powerFactor:    return String(localized: "power.factor")
        case .fromKVA:        return String(localized: "power.fromKVA")
        }
    }

    var unit: String {
        switch self {
        case .current:        return "A"
        case .apparentPower:  return "VA"
        case .activePower:    return "W"
        case .reactivePower:  return "VAR"
        case .powerFactor:    return ""
        case .fromKVA:        return ""
        }
    }
}

@Observable
final class PowerViewModel {
    var solveFor: PowerSolveFor = .apparentPower {
        didSet {
            if oldValue != solveFor {
                result = nil
                kvaActivePower = nil
                kvaReactivePower = nil
                kvaCurrent = nil
                hasCalculated = false
            }
        }
    }
    var voltageText: String = "" { didSet { invalidateCurrentResult() } }
    var currentText: String = ""
    var powerFactorText: String = "0,85" { didSet { invalidateCurrentResult() } }
    var activePowerText: String = ""
    var apparentPowerText: String = ""
    var powerText: String = "" { didSet { invalidateCurrentResult() } }
    var powerUnit: PowerInputUnit = .kW { didSet { invalidateCurrentResult() } }
    var isThreePhase: Bool = false { didSet { invalidateCurrentResult() } }

    var result: Double?
    var formulaUsed: String = ""
    var hasCalculated: Bool = false

    // kVA → sonuçlar
    var kvaActivePower: Double?
    var kvaReactivePower: Double?
    var kvaCurrent: Double?

    private var currentFromPower: Double? {
        guard let power = parseDouble(powerText), power > 0,
              let voltage = parseDouble(voltageText), voltage > 0 else { return nil }
        let powerFactor = powerUnit.isActivePower ? parseDouble(powerFactorText) : 1
        guard let powerFactor, powerFactor > 0, powerFactor <= 1 else { return nil }
        let current = PowerEngine.current(
            power: power, unit: powerUnit, voltage: voltage, powerFactor: powerFactor, isThreePhase: isThreePhase
        )
        return current.isFinite && current > 0 ? current : nil
    }

    private func invalidateCurrentResult() {
        guard solveFor == .current else { return }
        result = nil
        hasCalculated = false
    }

    var canCalculate: Bool {
        switch solveFor {
        case .current:        return currentFromPower != nil
        case .apparentPower:  return parseDouble(voltageText) != nil && parseDouble(currentText) != nil
        case .activePower:    return parseDouble(voltageText) != nil && parseDouble(currentText) != nil && parseDouble(powerFactorText) != nil
        case .reactivePower:  return parseDouble(voltageText) != nil && parseDouble(currentText) != nil && parseDouble(powerFactorText) != nil
        case .powerFactor:
            // S > 0 gerekli (cosφ = P/S) — 0 volt/amper hesapsız dönerdi ama buton aktif kalırdı
            guard let v = parseDouble(voltageText), v > 0,
                  let i = parseDouble(currentText), i > 0 else { return false }
            return parseDouble(activePowerText) != nil
        case .fromKVA:
            // V > 0 gerekli (I = S / (√3 × V))
            guard let v = parseDouble(voltageText), v > 0 else { return false }
            return parseDouble(apparentPowerText) != nil && parseDouble(powerFactorText) != nil
        }
    }

    func calculate() {
        switch solveFor {
        case .current:
            guard let current = currentFromPower else { return }
            result = current
            formulaUsed = PowerEngine.currentFormula(unit: powerUnit, isThreePhase: isThreePhase)
        case .apparentPower:
            guard let v = parseDouble(voltageText), let i = parseDouble(currentText) else { return }
            if isThreePhase {
                result = PowerEngine.threePhaseApparentPower(lineVoltage: v, lineCurrent: i)
                formulaUsed = "S = √3 × V × I"
            } else {
                result = PowerEngine.apparentPower(voltage: v, current: i)
                formulaUsed = "S = V × I"
            }
        case .activePower:
            guard let v = parseDouble(voltageText), let i = parseDouble(currentText), let pf = parseDouble(powerFactorText) else { return }
            if isThreePhase {
                result = PowerEngine.threePhaseActivePower(lineVoltage: v, lineCurrent: i, powerFactor: pf)
                formulaUsed = "P = √3 × V × I × cosφ"
            } else {
                let s = PowerEngine.apparentPower(voltage: v, current: i)
                result = PowerEngine.activePower(apparentPower: s, powerFactor: pf)
                formulaUsed = "P = S × cosφ"
            }
            if let r = result { activePowerText = formatForInput(r) }
        case .reactivePower:
            guard let v = parseDouble(voltageText), let i = parseDouble(currentText), let pf = parseDouble(powerFactorText) else { return }
            let s = isThreePhase
                ? PowerEngine.threePhaseApparentPower(lineVoltage: v, lineCurrent: i)
                : PowerEngine.apparentPower(voltage: v, current: i)
            result = PowerEngine.reactivePower(apparentPower: s, powerFactor: pf)
            formulaUsed = "Q = S × sinφ"
        case .powerFactor:
            guard let p = parseDouble(activePowerText), let v = parseDouble(voltageText), let i = parseDouble(currentText) else { return }
            let s = isThreePhase
                ? PowerEngine.threePhaseApparentPower(lineVoltage: v, lineCurrent: i)
                : PowerEngine.apparentPower(voltage: v, current: i)
            guard s > 0 else { return }
            result = PowerEngine.powerFactor(activePower: p, apparentPower: s)
            formulaUsed = "cosφ = P / S"
            if let r = result { powerFactorText = formatForInput(r) }
        case .fromKVA:
            guard let sKVA = parseDouble(apparentPowerText), let v = parseDouble(voltageText), let pf = parseDouble(powerFactorText) else { return }
            let sVA = sKVA * 1000.0
            kvaActivePower = PowerEngine.activePower(apparentPower: sVA, powerFactor: pf) / 1000.0  // kW
            kvaReactivePower = PowerEngine.reactivePower(apparentPower: sVA, powerFactor: pf) / 1000.0  // kVAR
            kvaCurrent = v > 0
                ? PowerEngine.currentFromApparentPower(apparentPower: sVA, voltage: v, isThreePhase: isThreePhase)
                : nil
            formulaUsed = isThreePhase
                ? "P = S × cosφ, Q = S × sinφ, I = S / (√3 × V)"
                : "P = S × cosφ, Q = S × sinφ, I = S / V"
        }
        hasCalculated = true
    }

    func saveToHistory(modelContext: ModelContext) {
        let record: CalculationRecord
        if solveFor == .fromKVA, let p = kvaActivePower {
            record = CalculationRecord(
                category: .power,
                title: "\(solveFor.title)",
                inputSummary: "S=\(apparentPowerText)kVA, V=\(voltageText)V",
                resultSummary: "P = \(p.formatted2) kW"
            )
        } else {
            guard let result else { return }
            let inputSummary = solveFor == .current
                ? "\(powerText) \(powerUnit.title), V=\(voltageText)V" + (powerUnit.isActivePower ? ", cosφ=\(powerFactorText)" : "")
                : "V=\(voltageText), I=\(currentText)"
            record = CalculationRecord(
                category: .power,
                title: "\(solveFor.title)",
                inputSummary: inputSummary,
                resultSummary: "\(solveFor.title) = \(result.formatted2) \(solveFor.unit)"
            )
        }
        modelContext.insert(record)
    }

    func clear() {
        voltageText = ""
        currentText = ""
        powerFactorText = "0,85"
        activePowerText = ""
        apparentPowerText = ""
        powerText = ""
        result = nil
        kvaActivePower = nil
        kvaReactivePower = nil
        kvaCurrent = nil
        hasCalculated = false
    }

    private func parseDouble(_ text: String) -> Double? {
        Double(localizedInput: text)
    }

    private func formatForInput(_ value: Double) -> String {
        String(value).replacingOccurrences(of: ".", with: ",")
    }
}

import Foundation

struct PowerEngine {
    static func apparentPower(voltage: Double, current: Double) -> Double {
        voltage * current
    }

    static func activePower(apparentPower: Double, powerFactor: Double) -> Double {
        apparentPower * powerFactor
    }

    static func reactivePower(apparentPower: Double, powerFactor: Double) -> Double {
        apparentPower * sin(acos(powerFactor))
    }

    static func powerFactor(activePower: Double, apparentPower: Double) -> Double {
        activePower / apparentPower
    }

    static func apparentPowerFromPQ(activePower: Double, reactivePower: Double) -> Double {
        sqrt(activePower * activePower + reactivePower * reactivePower)
    }

    static func threePhaseApparentPower(lineVoltage: Double, lineCurrent: Double) -> Double {
        sqrt(3.0) * lineVoltage * lineCurrent
    }

    static func threePhaseActivePower(lineVoltage: Double, lineCurrent: Double, powerFactor: Double) -> Double {
        sqrt(3.0) * lineVoltage * lineCurrent * powerFactor
    }

    /// Görünür güçten akım: 3 faz I = S / (√3 × U), 1 faz I = S / U
    static func currentFromApparentPower(apparentPower: Double, voltage: Double, isThreePhase: Bool) -> Double {
        isThreePhase
            ? apparentPower / (sqrt(3.0) * voltage)
            : apparentPower / voltage
    }

    /// Güçten hat akımı. Aktif güç (kW/MW) girilirse cosφ ile görünür güce çevrilir:
    /// 3 faz I = P / (√3 × U × cosφ) = S / (√3 × U); 1 faz I = P / (U × cosφ) = S / U
    static func current(power: Double, unit: PowerInputUnit, voltage: Double, powerFactor: Double, isThreePhase: Bool) -> Double {
        let watts = power * unit.multiplier
        let apparent = unit.isActivePower ? watts / powerFactor : watts
        return currentFromApparentPower(apparentPower: apparent, voltage: voltage, isThreePhase: isThreePhase)
    }

    static func currentFormula(unit: PowerInputUnit, isThreePhase: Bool) -> String {
        switch (unit.isActivePower, isThreePhase) {
        case (true, true):   return "I = P / (√3 × U × cosφ)"
        case (true, false):  return "I = P / (U × cosφ)"
        case (false, true):  return "I = S / (√3 × U)"
        case (false, false): return "I = S / U"
        }
    }
}

/// Güç girişi birimi — aktif (kW, MW) cosφ ister, görünür (kVA, MVA) istemez
enum PowerInputUnit: String, CaseIterable, Hashable {
    case kW, kVA, MW, MVA

    var isActivePower: Bool { self == .kW || self == .MW }

    var multiplier: Double {
        switch self {
        case .kW, .kVA: return 1_000
        case .MW, .MVA: return 1_000_000
        }
    }

    var title: String { rawValue }
}

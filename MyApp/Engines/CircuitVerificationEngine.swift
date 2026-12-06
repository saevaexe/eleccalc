import Foundation

struct CircuitVerificationResult: Equatable {
    enum Status: Equatable {
        case satisfied, notSatisfied, partiallyVerified
    }

    let loadCurrent: Double
    let ampacity: Double
    let conventionalTripCurrent: Double
    let voltageDropPercent: Double
    let fault: ShortCircuitResult
    let instantaneousTripCurrent: Double?
    let thermal: ThermalCheck
    let originIk3Max: Double
    let overload: ProtectionVerdict
    let voltageDrop: ProtectionVerdict
    let instantaneous: ProtectionVerdict
    let breakingCapacity: ProtectionVerdict
    /// MCCB: eşik geçilse de toplam kesme süresi üreticiden TN sınırıyla doğrulanmalı (ELC-049 P2)
    let requiresTripTimeCheck: Bool

    var status: Status {
        let checks = [overload, voltageDrop, instantaneous, thermal.verdict, breakingCapacity]
        if checks.contains(.notSatisfied) { return .notSatisfied }
        return checks.allSatisfy { $0 == .satisfied } && !requiresTripTimeCheck ? .satisfied : .partiallyVerified
    }
}

struct CircuitVerificationEngine {
    struct Load {
        let current: Double
        let phase: PhaseConfiguration
        let powerFactor: Double
        let dropLimit: Double
    }

    struct Source {
        let lineVoltage: Double
        let transformerKVA: Double
        let ukPercent: Double
        let loadLossKW: Double?
        let networkMaxMVA: Double?
        let networkMinMVA: Double?
        let tolerance: VoltageTolerance

        func fault(cable: ShortCircuitCable?) -> ShortCircuitResult? {
            ShortCircuitEngine.calculate(
                voltage: lineVoltage, transformerKVA: transformerKVA, ukPercent: ukPercent,
                loadLossKW: loadLossKW, networkMVAMax: networkMaxMVA, networkMVAMin: networkMinMVA,
                tolerance: tolerance, cable: cable
            )
        }
    }

    struct Protection {
        let device: ProtectiveDevice
        let rating: Double
        let instantaneousSetting: Double?
        var dUpperMultiple: Double? = nil
        let breakingCapacity: Double?
        let letThroughI2t: Double?
        let verifiedMaximum: Double?
    }

    static func loadVoltage(lineVoltage: Double, phase: PhaseConfiguration) -> Double {
        phase == .singlePhase ? lineVoltage / sqrt(3) : lineVoltage
    }

    static func verify(
        load: Load, cable: ShortCircuitCable, method: InstallMethod, ambientTemp: Int,
        circuitCount: Int, source: Source, protection: Protection
    ) -> CircuitVerificationResult? {
        let positive = [load.current, load.dropLimit, protection.rating,
                        protection.instantaneousSetting, protection.dUpperMultiple, protection.breakingCapacity,
                        protection.letThroughI2t, protection.verifiedMaximum].compactMap { $0 }
        guard positive.allSatisfy({ $0.isFinite && $0 > 0 }),
              protection.dUpperMultiple.map(BreakerSelectionEngine.isValidDUpperMultiple) ?? true,
              load.powerFactor > 0, load.powerFactor <= 1,
              CableAmpacityEngine.sizingTemperatureRange.contains(ambientTemp),
              let groupFactor = CableAmpacityEngine.sizingGroupingFactor(circuitCount: circuitCount, method: method),
              let base = CableAmpacityEngine.baseAmpacity(
                crossSection: cable.phaseSection, material: cable.material, insulation: cable.insulation, method: method
              ),
              let fault = source.fault(cable: cable),
              let origin = source.fault(cable: nil) else { return nil }

        let tempFactor = CableAmpacityEngine.temperatureFactor(
            insulation: cable.insulation, ambientTemp: ambientTemp, method: method
        )
        let ampacity = CableAmpacityEngine.correctedAmpacity(base: base, tempFactor: tempFactor, groupFactor: groupFactor)
        let rating = protection.rating
        let tripCurrent = BreakerSelectionEngine.conventionalTrippingFactor(device: protection.device, rating: rating) * rating
        let overload = load.current <= rating && rating <= ampacity && tripCurrent <= 1.45 * ampacity
        let drop = CableSectionEngine.voltageDropPercent(
            current: load.current, length: cable.length, section: cable.phaseSection, material: cable.material,
            voltage: loadVoltage(lineVoltage: source.lineVoltage, phase: load.phase), phaseConfig: load.phase,
            powerFactor: load.powerFactor, reactancePerKm: cable.reactancePerKm
        )
        let withinScope = BreakerSelectionEngine.isWithinMcbScope(
            device: protection.device, systemVoltage: source.lineVoltage, rating: rating
        )
        let instantaneousCurrent = withinScope ? BreakerSelectionEngine.instantaneousTripCurrent(
            device: protection.device, rating: rating, instantaneousSetting: protection.instantaneousSetting,
            dUpperMultiple: protection.dUpperMultiple
        ) : nil
        guard drop.isFinite, tripCurrent.isFinite, instantaneousCurrent?.isFinite != false else { return nil }
        let instantaneous = BreakerSelectionEngine.disconnectionVerdict(
            device: protection.device, systemVoltage: source.lineVoltage, rating: rating,
            instantaneousSetting: protection.instantaneousSetting, dUpperMultiple: protection.dUpperMultiple,
            ik1Min: fault.ik1Min, basis: fault.minimumBasis
        )

        return CircuitVerificationResult(
            loadCurrent: load.current, ampacity: ampacity, conventionalTripCurrent: tripCurrent,
            voltageDropPercent: drop, fault: fault, instantaneousTripCurrent: instantaneousCurrent,
            thermal: BreakerSelectionEngine.thermalCheck(
                material: cable.material, insulation: cable.insulation, phaseSection: cable.phaseSection,
                peSection: cable.peSection, letThroughI2t: protection.letThroughI2t
            ),
            originIk3Max: origin.ik3Max,
            overload: overload ? .satisfied : .notSatisfied,
            voltageDrop: drop <= load.dropLimit ? .satisfied : .notSatisfied,
            instantaneous: instantaneous,
            breakingCapacity: protection.breakingCapacity.map {
                BreakerSelectionEngine.breakingCapacityVerdict(
                    capacity: $0, verifiedMaximum: protection.verifiedMaximum, estimatedMaximum: origin.ik3Max
                )
            } ?? .unverifiable(.missingBreakingCapacity),
            requiresTripTimeCheck: protection.device == .mccb && instantaneous == .satisfied
        )
    }
}

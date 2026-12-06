import Foundation

enum ConductorMaterial: String, CaseIterable, Hashable, Identifiable {
    var id: String { rawValue }
    case copper
    case aluminum

    var resistivity: Double {
        switch self {
        case .copper:    return AppConstants.Material.copperResistivity
        case .aluminum:  return AppConstants.Material.aluminumResistivity
        }
    }

    var title: String {
        switch self {
        case .copper:    return String(localized: "material.copper")
        case .aluminum:  return String(localized: "material.aluminum")
        }
    }
}

enum PhaseConfiguration: String, CaseIterable, Hashable {
    case singlePhase
    case threePhase

    var title: String {
        switch self {
        case .singlePhase: return String(localized: "phase.single")
        case .threePhase:  return String(localized: "phase.three")
        }
    }

    var factor: Double {
        switch self {
        case .singlePhase: return 2.0
        case .threePhase:  return sqrt(3.0)
        }
    }
}

struct CableSectionEngine {
    static let standardSections: [Double] = AppConstants.StandardCableSections.iec

    /// Gerilim düşümü için asgari kesit (IEC 60364-5-52 Ek G):
    /// ΔU = k·I·L·(ρ·cosφ/S + x·sinφ) ≤ ΔUmaks → S ≥ ρ·cosφ / (ΔUmaks/(k·I·L) − x·sinφ).
    /// Reaktans tek başına sınırı aşıyorsa hiçbir kesit yetmez → .infinity. cosφ = 1, x = 0: omik formül.
    static func minimumCrossSection(
        current: Double,
        length: Double,
        material: ConductorMaterial,
        voltage: Double,
        maxDropPercent: Double,
        phaseConfig: PhaseConfiguration,
        powerFactor: Double = 1,
        reactancePerKm: Double = 0
    ) -> Double {
        let maxDrop = voltage * (maxDropPercent / 100.0)
        let sinPhi = sqrt(max(0, 1 - powerFactor * powerFactor))
        let available = maxDrop / (phaseConfig.factor * current * length) - reactancePerKm / 1000 * sinPhi
        guard available > 0 else { return .infinity }
        return material.resistivity * powerFactor / available
    }

    static func recommendedSection(minimumSection: Double) -> Double? {
        standardSections.first { $0 >= minimumSection }
    }

    /// Birleşik boyutlandırma: gerilim düşümü + düzeltilmiş taşıma kapasitesi (IEC 60364-5-52).
    /// Faz başına 1…maxParallel paralel kablo denenir; ilk uygun sayıda her iki koşulu sağlayan en küçük kesit seçilir.
    /// Paralel kablolar gruplamada ayrı devre sayılır (B.52.17 ve B.52.19): (circuitCount − 1) + n.
    static func size(
        current: Double,
        length: Double,
        voltage: Double,
        maxDropPercent: Double,
        material: ConductorMaterial,
        phaseConfig: PhaseConfiguration,
        insulation: InsulationType,
        method: InstallMethod,
        ambientTemp: Int,
        circuitCount: Int,
        maxParallel: Int = 12,
        powerFactor: Double = 1,
        reactancePerKm: Double = 0
    ) -> CableSizingResult? {
        guard [current, length, voltage, maxDropPercent].allSatisfy({ $0.isFinite && $0 > 0 }),
              powerFactor.isFinite, powerFactor > 0, powerFactor <= 1,
              reactancePerKm.isFinite, reactancePerKm >= 0,
              CableAmpacityEngine.sizingTemperatureRange.contains(ambientTemp),
              CableAmpacityEngine.sizingCircuitRange.contains(circuitCount),
              maxParallel > 0 else { return nil }
        // n paralel kabloda her kol I/n taşır; R ve X birlikte n'e bölünür → kol başına asgari kesit
        func minimumPerCable(_ count: Int) -> Double {
            minimumCrossSection(
                current: current / Double(count), length: length, material: material,
                voltage: voltage, maxDropPercent: maxDropPercent, phaseConfig: phaseConfig,
                powerFactor: powerFactor, reactancePerKm: reactancePerKm
            )
        }
        let minimumForDrop = minimumPerCable(1)
        let tempFactor = CableAmpacityEngine.temperatureFactor(insulation: insulation, ambientTemp: ambientTemp, method: method)

        let availableParallel = CableAmpacityEngine.sizingCircuitRange.upperBound - circuitCount + 1
        for count in 1...min(maxParallel, availableParallel) {
            guard let groupFactor = CableAmpacityEngine.sizingGroupingFactor(
                circuitCount: circuitCount - 1 + count, method: method
            ) else { break }
            let perConductor = current / Double(count)
            var smallestSectionForDrop: Double?
            let minimumForCount = minimumPerCable(count)
            guard minimumForCount.isFinite else { continue }
            for section in CableAmpacityEngine.standardSections where section >= minimumForCount {
                guard let base = CableAmpacityEngine.baseAmpacity(
                    crossSection: section, material: material, insulation: insulation, method: method
                ) else { continue }
                if smallestSectionForDrop == nil { smallestSectionForDrop = section }
                let corrected = CableAmpacityEngine.correctedAmpacity(base: base, tempFactor: tempFactor, groupFactor: groupFactor)
                guard corrected >= perConductor else { continue }

                let drop = voltageDropPercent(
                    current: current / Double(count), length: length, section: section,
                    material: material, voltage: voltage, phaseConfig: phaseConfig,
                    powerFactor: powerFactor, reactancePerKm: reactancePerKm
                )
                return CableSizingResult(
                    parallelCount: count,
                    section: section,
                    minimumSectionForDrop: minimumForDrop,
                    currentPerConductor: perConductor,
                    correctedAmpacity: corrected,
                    tempFactor: tempFactor,
                    groupFactor: groupFactor,
                    voltageDropPercent: drop,
                    governedBy: smallestSectionForDrop == section ? .voltageDrop : .ampacity
                )
            }
        }
        return nil
    }

    /// Gerçekleşen gerilim düşümü, % (IEC 60364-5-52 Ek G): k·I·L·(ρ·cosφ/S + x·sinφ) / U.
    /// Paralel kablolarda kol akımı (I/n) ve kol kesiti (S) verilir.
    static func voltageDropPercent(
        current: Double, length: Double, section: Double,
        material: ConductorMaterial, voltage: Double, phaseConfig: PhaseConfiguration,
        powerFactor: Double = 1, reactancePerKm: Double = 0
    ) -> Double {
        let sinPhi = sqrt(max(0, 1 - powerFactor * powerFactor))
        let perMetre = material.resistivity * powerFactor / section + reactancePerKm / 1000 * sinPhi
        return phaseConfig.factor * current * length * perMetre / voltage * 100
    }
}

struct CableSizingResult: Equatable {
    enum Criterion: Equatable { case voltageDrop, ampacity }

    let parallelCount: Int
    let section: Double
    let minimumSectionForDrop: Double
    let currentPerConductor: Double
    let correctedAmpacity: Double
    let tempFactor: Double
    let groupFactor: Double
    let voltageDropPercent: Double
    let governedBy: Criterion
}

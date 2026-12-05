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

    static func minimumCrossSection(
        current: Double,
        length: Double,
        material: ConductorMaterial,
        voltage: Double,
        maxDropPercent: Double,
        phaseConfig: PhaseConfiguration
    ) -> Double {
        let maxDrop = voltage * (maxDropPercent / 100.0)
        return (material.resistivity * length * current * phaseConfig.factor) / maxDrop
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
        maxParallel: Int = 12
    ) -> CableSizingResult? {
        guard [current, length, voltage, maxDropPercent].allSatisfy({ $0.isFinite && $0 > 0 }),
              CableAmpacityEngine.sizingTemperatureRange.contains(ambientTemp),
              CableAmpacityEngine.sizingCircuitRange.contains(circuitCount),
              maxParallel > 0 else { return nil }
        let minimumForDrop = minimumCrossSection(
            current: current, length: length, material: material,
            voltage: voltage, maxDropPercent: maxDropPercent, phaseConfig: phaseConfig
        )
        let tempFactor = CableAmpacityEngine.temperatureFactor(insulation: insulation, ambientTemp: ambientTemp, method: method)

        let availableParallel = CableAmpacityEngine.sizingCircuitRange.upperBound - circuitCount + 1
        for count in 1...min(maxParallel, availableParallel) {
            guard let groupFactor = CableAmpacityEngine.sizingGroupingFactor(
                circuitCount: circuitCount - 1 + count, method: method
            ) else { break }
            let perConductor = current / Double(count)
            var smallestSectionForDrop: Double?
            for section in CableAmpacityEngine.standardSections where section >= minimumForDrop / Double(count) {
                guard let base = CableAmpacityEngine.baseAmpacity(
                    crossSection: section, material: material, insulation: insulation, method: method
                ) else { continue }
                if smallestSectionForDrop == nil { smallestSectionForDrop = section }
                let corrected = CableAmpacityEngine.correctedAmpacity(base: base, tempFactor: tempFactor, groupFactor: groupFactor)
                guard corrected >= perConductor else { continue }

                let drop = voltageDropPercent(
                    current: current, length: length, section: section * Double(count),
                    material: material, voltage: voltage, phaseConfig: phaseConfig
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

    /// Seçilen toplam kesitte (n × S) gerçekleşen omik gerilim düşümü, %
    static func voltageDropPercent(
        current: Double, length: Double, section: Double,
        material: ConductorMaterial, voltage: Double, phaseConfig: PhaseConfiguration
    ) -> Double {
        (material.resistivity * length * current * phaseConfig.factor / section) / voltage * 100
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

import Foundation

struct VoltageDropEngine {
    /// ΔU = k·I·L·(ρ·cosφ/S + x·sinφ) — IEC 60364-5-52 Ek G (k: 1 faz 2, 3 faz √3; x Ω/km).
    /// cosφ = 1 ve x = 0 için omik formül: k·ρ·L·I/S.
    static func voltageDrop(
        current: Double,
        length: Double,
        crossSection: Double,
        material: ConductorMaterial,
        phaseConfig: PhaseConfiguration,
        powerFactor: Double = 1,
        reactancePerKm: Double = 0
    ) -> Double {
        let sinPhi = sqrt(max(0, 1 - powerFactor * powerFactor))
        let perMetre = material.resistivity * powerFactor / crossSection + reactancePerKm / 1000 * sinPhi
        return phaseConfig.factor * current * length * perMetre
    }

    static func voltageDropPercent(voltageDrop: Double, systemVoltage: Double) -> Double {
        (voltageDrop / systemVoltage) * 100.0
    }

    static func maxLength(
        current: Double,
        crossSection: Double,
        material: ConductorMaterial,
        systemVoltage: Double,
        maxDropPercent: Double,
        phaseConfig: PhaseConfiguration,
        powerFactor: Double = 1,
        reactancePerKm: Double = 0
    ) -> Double {
        let maxDrop = systemVoltage * (maxDropPercent / 100.0)
        let perMetreDrop = voltageDrop(
            current: current, length: 1, crossSection: crossSection, material: material,
            phaseConfig: phaseConfig, powerFactor: powerFactor, reactancePerKm: reactancePerKm
        )
        return maxDrop / perMetreDrop
    }
}

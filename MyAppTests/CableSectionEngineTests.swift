import XCTest
@testable import ElecCalc

final class CableSectionEngineTests: XCTestCase {

    // Referans değerler elle hesaplandı (ρ70: Cu=0.0210, Al=0.0336 Ω·mm²/m)

    func testMinimumCrossSection_singlePhase_copper() {
        // S = (ρ × L × I × k) / ΔU_max = (0.0210 × 50 × 20 × 2) / 6.9 = 6.08696 mm²
        let result = CableSectionEngine.minimumCrossSection(
            current: 20, length: 50, material: .copper,
            voltage: 230, maxDropPercent: 3, phaseConfig: .singlePhase
        )
        XCTAssertEqual(result, 6.08696, accuracy: 1e-4)
    }

    func testMinimumCrossSection_threePhase_aluminum() {
        // S = (0.0336 × 100 × 50 × √3) / (400 × 0.05) = 14.5492 mm²
        let result = CableSectionEngine.minimumCrossSection(
            current: 50, length: 100, material: .aluminum,
            voltage: 400, maxDropPercent: 5, phaseConfig: .threePhase
        )
        XCTAssertEqual(result, 14.5492, accuracy: 1e-3)
    }

    func testRecommendedSection() {
        // 6.087 → en yakın standart = 10 mm² (6'yı aştığı için)
        XCTAssertEqual(CableSectionEngine.recommendedSection(minimumSection: 6.087), 10.0)
        // 1.0 → 1.5 mm²
        XCTAssertEqual(CableSectionEngine.recommendedSection(minimumSection: 1.0), 1.5)
        // 300 → 300 mm²
        XCTAssertEqual(CableSectionEngine.recommendedSection(minimumSection: 300.0), 300.0)
        // 301 → nil (standart dışı)
        XCTAssertNil(CableSectionEngine.recommendedSection(minimumSection: 301.0))
    }
}

final class CableSizingTests: XCTestCase {

    private func size(
        _ current: Double, length: Double, voltage: Double = 400, drop: Double = 3,
        phase: PhaseConfiguration = .threePhase, material: ConductorMaterial = .copper,
        insulation: InsulationType = .xlpe, method: InstallMethod = .air,
        temp: Int = 30, circuits: Int = 1
    ) -> CableSizingResult? {
        CableSectionEngine.size(
            current: current, length: length, voltage: voltage, maxDropPercent: drop,
            material: material, phaseConfig: phase, insulation: insulation, method: method,
            ambientTemp: temp, circuitCount: circuits
        )
    }

    func testShortHighCurrentRunIsGovernedByAmpacity() {
        // 100 A, 5 m: gerilim düşümü 1,5 mm² yeter, ama Cu XLPE havada 16 mm² = 100 A gerekir
        let r = size(100, length: 5)
        XCTAssertEqual(r?.parallelCount, 1)
        XCTAssertEqual(r?.section, 16)
        XCTAssertEqual(r?.governedBy, .ampacity)
        XCTAssertEqual(r?.correctedAmpacity ?? 0, 100, accuracy: 1e-9)
    }

    func testLongLowCurrentRunIsGovernedByVoltageDrop() {
        // 16 A, 1 faz 230 V, 60 m, %3: asgari 0,0210·60·16·2 / 6,9 ≈ 5,84 → 6 mm² (taşıma 2,5 mm² yeterdi)
        let r = size(16, length: 60, voltage: 230, phase: .singlePhase)
        XCTAssertEqual(r?.section, 6)
        XCTAssertEqual(r?.governedBy, .voltageDrop)
        XCTAssertLessThanOrEqual(r?.voltageDropPercent ?? 100, 3)
    }

    func testGroupingWithOtherCircuits() {
        // 3 devre → kG 0,70; 100 A için taban ≥ 142,9 A → 35 mm² (158 A)
        let r = size(100, length: 5, circuits: 3)
        XCTAssertEqual(r?.section, 35)
        XCTAssertEqual(r?.groupFactor ?? 0, 0.70, accuracy: 1e-9)
    }

    func testCustomerCase2MVAAt400V() {
        // 2 MVA, 400 V → 2886,75 A; 30 m, %2, Cu XLPE havada.
        // Paralel kablolar birbirini gruplar: n = 12 → kG 0,45 → Iz = 538 · 0,45 = 242,1 A ≥ 240,6 A
        let current = 2_000_000 / (sqrt(3.0) * 400)
        let r = size(current, length: 30, drop: 2)
        XCTAssertEqual(r?.parallelCount, 12)
        XCTAssertEqual(r?.section, 240)
        XCTAssertEqual(r?.governedBy, .ampacity)
        XCTAssertGreaterThanOrEqual(r?.correctedAmpacity ?? 0, r?.currentPerConductor ?? .infinity)
    }

    func testUndergroundReferenceTemperature() {
        // Toprakta referans 20 °C → kT = 1; Cu XLPE D1 50 mm² = 135 A
        let r = size(130, length: 10, method: .underground, temp: 20)
        XCTAssertEqual(r?.tempFactor ?? 0, 1.0, accuracy: 1e-9)
        XCTAssertEqual(r?.section, 50)
    }

    func testHotAmbientIncreasesSection() {
        // 45 °C XLPE havada kT 0,87: 100 A → taban ≥ 114,9 A → 25 mm² (127 A)
        XCTAssertEqual(size(100, length: 5, temp: 45)?.section, 25)
    }

    func testBuriedDuctGroupingDiffersFromAirBunching() {
        let r = size(110, length: 5, method: .underground, temp: 20, circuits: 2)
        XCTAssertEqual(r?.groupFactor, 0.85)
        XCTAssertEqual(r?.section, 50)
        XCTAssertEqual(CableAmpacityEngine.sizingGroupingFactor(circuitCount: 18, method: .underground), 0.37)
        XCTAssertEqual(CableAmpacityEngine.sizingGroupingFactor(circuitCount: 10, method: .air), 0.45)
    }

    func testSizingStaysWithinTabulatedLimits() {
        XCTAssertNil(size(100, length: 5, temp: 61))
        XCTAssertNil(size(100, length: 5, circuits: 21))
        XCTAssertNil(size(250, length: 5, circuits: 20))
    }

    func testOutOfRangeReturnsNil() {
        XCTAssertNil(size(8000, length: 30))
        XCTAssertNil(size(0, length: 30))
    }
}

final class CableSectionInputTests: XCTestCase {
    func testFrenchCurrentPasteAndResultInvalidation() {
        let model = CableSectionViewModel()
        model.currentText = "2\u{202F}886,75"
        model.lengthText = "30"
        model.voltageText = "400"
        model.maxDropPercentText = "2"
        model.phaseConfig = .threePhase
        XCTAssertTrue(model.canCalculate)
        model.calculate()
        XCTAssertEqual(model.sectionDisplay, "12 × 240")

        model.maxDropPercentText = "1"
        XCTAssertFalse(model.hasCalculated)
        XCTAssertNil(model.sizing)

        model.circuitCountText = "2,5"
        XCTAssertFalse(model.canCalculate)
    }

    // MARK: Reaktans (IEC 60364-5-52 Ek G)

    func testMinimumSectionWithReactance() {
        // 1 faz 16 A, 60 m, 230 V, %3, cosφ 0,85, x 0,08 → S ≥ 5,025893 mm² (omik: 5,84)
        let s = CableSectionEngine.minimumCrossSection(
            current: 16, length: 60, material: .copper, voltage: 230, maxDropPercent: 3,
            phaseConfig: .singlePhase, powerFactor: 0.85, reactancePerKm: 0.08
        )
        XCTAssertEqual(s, 5.025893, accuracy: 1e-5)
    }

    func testReactanceAloneExceedsLimit() {
        // 400 A, 300 m, %1: x·sinφ tek başına sınırı aşar → hiçbir tek kesit yetmez
        let s = CableSectionEngine.minimumCrossSection(
            current: 400, length: 300, material: .copper, voltage: 400, maxDropPercent: 1,
            phaseConfig: .threePhase, powerFactor: 0.85, reactancePerKm: 0.08
        )
        XCTAssertEqual(s, .infinity)
    }

    func testReactanceForcesMoreParallelCables() throws {
        // Omik model 5 × 240 mm² ile yetinirdi (toplam ≥ 1091 mm²); reaktansla kol başına
        // S ≥ ρ·cosφ / (ΔU/(√3·I/n·L) − x·sinφ) → n ≤ 6'da > 240 mm² → en az 7 kol
        let r = try XCTUnwrap(CableSectionEngine.size(
            current: 400, length: 300, voltage: 400, maxDropPercent: 1, material: .copper,
            phaseConfig: .threePhase, insulation: .xlpe, method: .air, ambientTemp: 30, circuitCount: 1,
            powerFactor: 0.85, reactancePerKm: 0.08
        ))
        XCTAssertGreaterThanOrEqual(r.parallelCount, 7)
        XCTAssertLessThanOrEqual(r.voltageDropPercent, 1 + 1e-9)
    }

    func testCustomerCaseWithReactanceKeepsSelection() throws {
        // 2 MVA vakası cosφ 0,85, x 0,08: seçim aynı (12 × 240, taşıma belirler), düşüm %0,364118
        let current = 2_000_000 / (sqrt(3.0) * 400)
        let r = try XCTUnwrap(CableSectionEngine.size(
            current: current, length: 30, voltage: 400, maxDropPercent: 2, material: .copper,
            phaseConfig: .threePhase, insulation: .xlpe, method: .air, ambientTemp: 30, circuitCount: 1,
            powerFactor: 0.85, reactancePerKm: 0.08
        ))
        XCTAssertEqual(r.parallelCount, 12)
        XCTAssertEqual(r.section, 240)
        XCTAssertEqual(r.voltageDropPercent, 0.364118, accuracy: 1e-6)
    }

    func testInvalidPowerFactorRejected() {
        for pf in [0.0, -0.5, 1.2, .nan] {
            XCTAssertNil(CableSectionEngine.size(
                current: 50, length: 30, voltage: 400, maxDropPercent: 3, material: .copper,
                phaseConfig: .threePhase, insulation: .xlpe, method: .air, ambientTemp: 30, circuitCount: 1,
                powerFactor: pf, reactancePerKm: 0.08
            ))
        }
    }
}

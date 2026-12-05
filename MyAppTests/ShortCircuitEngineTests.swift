import XCTest
@testable import ElecCalc

final class ShortCircuitEngineTests: XCTestCase {

    func testTotalImpedance() {
        // Z = √(R² + X²) = √(3² + 4²) = 5
        XCTAssertEqual(ShortCircuitEngine.totalImpedance(resistance: 3, reactance: 4), 5.0, accuracy: 1e-9)
    }

    func testShortCircuitCurrent3Phase() {
        // Isc = U / (√3 × Z) = 400 / (√3 × 0.1) = 2309.401 A
        let result = ShortCircuitEngine.shortCircuitCurrent3Phase(voltage: 400, impedance: 0.1)
        XCTAssertEqual(result, 2309.401, accuracy: 1e-2)
    }

    func testShortCircuitCurrent1Phase() {
        // Isc = U / (2 × Z) = 230 / (2 × 0.05) = 2300 A
        XCTAssertEqual(ShortCircuitEngine.shortCircuitCurrent1Phase(voltage: 230, impedance: 0.05), 2300.0, accuracy: 1e-6)
    }

    func testCableImpedance() {
        // R/km=0.727, X/km=0.08, L=50m → Z = √(0.03635² + 0.004²) = 0.0365694 Ω
        let result = ShortCircuitEngine.cableImpedance(resistancePerKm: 0.727, reactancePerKm: 0.08, lengthM: 50)
        XCTAssertEqual(result, 0.0365694, accuracy: 1e-6)
    }

    func testTransformerImpedance() {
        // Zt = (Uk%/100) × (U²/Sn) = (4/100) × (400²/1000000) = 0.0064 Ω
        let result = ShortCircuitEngine.transformerImpedance(ukPercent: 4, secondaryVoltage: 400, nominalPowerVA: 1_000_000)
        XCTAssertEqual(result, 0.0064, accuracy: 1e-9)
    }

    func testCombinedImpedance() {
        // Zt=0.0064 (≈Xt), Rc=0.727×50/1000=0.03635, Xc=0.08×50/1000=0.004
        // Zk = √(0.03635² + (0.0064+0.004)²) = 0.0378085 Ω
        let result = ShortCircuitEngine.combinedImpedance(
            transformerImpedance: 0.0064,
            resistancePerKm: 0.727, reactancePerKm: 0.08, lengthM: 50
        )
        XCTAssertEqual(result, 0.0378085, accuracy: 1e-6)
    }

    func testCombinedImpedance_lessThanScalarSum() {
        // Kompleks toplam skaler toplamdan her zaman küçük veya eşittir
        let zt = ShortCircuitEngine.transformerImpedance(ukPercent: 4, secondaryVoltage: 400, nominalPowerVA: 630_000)
        let zCable = ShortCircuitEngine.cableImpedance(resistancePerKm: 0.727, reactancePerKm: 0.08, lengthM: 80)
        let combined = ShortCircuitEngine.combinedImpedance(
            transformerImpedance: zt,
            resistancePerKm: 0.727, reactancePerKm: 0.08, lengthM: 80
        )
        XCTAssertLessThan(combined, zt + zCable)
        XCTAssertGreaterThan(combined, max(zt, zCable))
    }

    func testPeakShortCircuitCurrent() {
        // ip = κ × √2 × Isc = 1.8 × √2 × 10000 = 25455.84 A
        let result = ShortCircuitEngine.peakShortCircuitCurrent(rmsCurrent: 10000, kappa: 1.8)
        XCTAssertEqual(result, 25455.84, accuracy: 1e-1)
    }
}

// MARK: - F1: IEC 60909 maks/min kısa devre
// Beklenen değerler motordan bağımsız Python karmaşık sayı hesabıyla üretildi;
// zayıf şebeke vakası Codex'in ELC-014 bağımsız hesabıyla da (14,180 / 10,401 kA) örtüşüyor.
final class ShortCircuitIEC60909Tests: XCTestCase {

    private func calc(
        kva: Double = 630, uk: Double = 6, pk: Double? = nil,
        skMax: Double? = nil, skMin: Double? = nil,
        tolerance: VoltageTolerance = .plus6, cable: ShortCircuitCable? = nil, voltage: Double = 400
    ) -> ShortCircuitResult? {
        ShortCircuitEngine.calculate(
            voltage: voltage, transformerKVA: kva, ukPercent: uk, loadLossKW: pk,
            networkMVAMax: skMax, networkMVAMin: skMin, tolerance: tolerance, cable: cable
        )
    }

    func testTransformerOnly_matchesInOverUkWithCorrection() throws {
        // In/uk = 909,33/0,06 = 15155 A; × c_max 1,05 / K_T 0,962838 = 16527,4 A; R=0 → κ = 2
        let r = try XCTUnwrap(calc())
        XCTAssertEqual(r.transformerCorrection, 0.962838, accuracy: 1e-6)
        XCTAssertEqual(r.ik3Max, 16527.411, accuracy: 1e-2)
        XCTAssertEqual(r.kappa, 2.0, accuracy: 1e-9)
        XCTAssertEqual(r.ik1Max, r.ik3Max, accuracy: 1e-6)
        XCTAssertEqual(r.ik1Min, 14397.672, accuracy: 1e-2)
        XCTAssertEqual(r.minimumBasis, .estimated) // Sk" min yok → alt sınır değil
        XCTAssertNil(r.endTemperaturePhase)
    }

    func testWeakMinimumNetworkLowersIk1Min() throws {
        // Aynı trafo, Sk" maks 500 MVA. Min hesapta Sk" c_Q = 1,00 ile (IEC 60909; ELC-018):
        // min 500 → 14,200 kA, min 20 (Pk 6,5) → 10,671 kA (c_Q 1,10 ile 14,180 / 10,401 idi)
        let same = try XCTUnwrap(calc(skMax: 500, skMin: 500))
        XCTAssertEqual(same.ik1Min, 14199.855, accuracy: 1e-2)
        let weak = try XCTUnwrap(calc(pk: 6.5, skMax: 500, skMin: 20))
        XCTAssertEqual(weak.ik1Min, 10670.527, accuracy: 1e-2)
        XCTAssertEqual(weak.minimumBasis, .calculated)
        XCTAssertEqual(weak.ik3Max, 16133.025, accuracy: 1e-2) // maks yalnız Sk" maks'ı kullanır
    }

    func testFullCase_copperXLPE_IEC60228() throws {
        // Cu XLPE 95/50 mm², 50 m, X 0,08; Pk 6,5 kW; Sk" 500/250 MVA
        // maks: ρ20/S (0,017241) — min: IEC 60228 0,193/0,387 Ω/km, 250 °C
        let r = try XCTUnwrap(calc(pk: 6.5, skMax: 500, skMin: 250, cable: ShortCircuitCable(
            material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 50, length: 50, reactancePerKm: 0.08)))
        XCTAssertEqual(r.ik3Max, 10963.504, accuracy: 1e-2)
        XCTAssertEqual(r.kappa, 1.173275, accuracy: 1e-6)
        XCTAssertEqual(r.peak, 18191.316, accuracy: 1e-2)
        XCTAssertEqual(r.ik1Max, 6604.337, accuracy: 1e-2)
        XCTAssertEqual(r.ik1Min, 3489.423, accuracy: 1e-2)
        XCTAssertEqual(r.loopImpedanceMin.magnitude, 0.062874, accuracy: 1e-6)
        XCTAssertEqual(r.endTemperaturePhase, 250)
        XCTAssertEqual(r.minimumBasis, .calculated)
    }

    func testAluminumPVC_plus10Tolerance() throws {
        // 1000 kVA, Pk 10,5 kW, Sk" maks 250 MVA, min yok; Al PVC 35/16 mm², 120 m; c 1,10 / 0,90
        let r = try XCTUnwrap(calc(kva: 1000, pk: 10.5, skMax: 250, tolerance: .plus10, cable: ShortCircuitCable(
            material: .aluminum, insulation: .pvc, phaseSection: 35, peSection: 16, length: 120, reactancePerKm: 0.08)))
        XCTAssertEqual(r.cMax, 1.10)
        XCTAssertEqual(r.cMin, 0.90)
        XCTAssertEqual(r.ik3Max, 2524.049, accuracy: 1e-2)
        XCTAssertEqual(r.ik1Max, 814.219, accuracy: 1e-2)
        XCTAssertEqual(r.ik1Min, 397.736, accuracy: 1e-2)
        XCTAssertEqual(r.endTemperaturePhase, 160)
        XCTAssertEqual(r.minimumBasis, .estimated)
    }

    func testPVCAbove300mm2UsesLowerEndTemperature() throws {
        // IEC 60364-4-43 T43A: PVC > 300 mm² → 140 °C; PE 240 mm² → 160 °C (ELC-018)
        XCTAssertEqual(ShortCircuitEngine.shortCircuitEndTemperature(insulation: .pvc, section: 300), 160)
        XCTAssertEqual(ShortCircuitEngine.shortCircuitEndTemperature(insulation: .pvc, section: 400), 140)
        XCTAssertEqual(ShortCircuitEngine.shortCircuitEndTemperature(insulation: .xlpe, section: 630), 250)
        let r = try XCTUnwrap(calc(kva: 1000, pk: 10.5, cable: ShortCircuitCable(
            material: .copper, insulation: .pvc, phaseSection: 400, peSection: 240, length: 30, reactancePerKm: 0.08)))
        XCTAssertEqual(r.endTemperaturePhase, 140)
        XCTAssertEqual(r.endTemperaturePE, 160)
        XCTAssertEqual(r.ik3Max, 20431.741, accuracy: 1e-2)
        XCTAssertEqual(r.ik1Min, 13702.971, accuracy: 1e-2)
    }

    func testMaximumUsesNominalResistance() throws {
        // ELC-018 örneği: 95 mm², 61 m. IEC 60228 üst sınırı (0,193) 9,957 kA; ρ20/S (0,18148) daha yüksek → 10,126 kA
        XCTAssertEqual(ShortCircuitEngine.nominalResistance20(material: .copper, section: 95, length: 1000), 0.181484, accuracy: 1e-6)
        let r = try XCTUnwrap(calc(pk: 6.5, skMax: 500, cable: ShortCircuitCable(
            material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 95, length: 61, reactancePerKm: 0.08)))
        XCTAssertEqual(r.ik3Max, 10125.569, accuracy: 1e-2)
        XCTAssertGreaterThan(r.ik3Max, 10086)
    }

    func testRejectsNonFiniteOrDegenerateResults() {
        XCTAssertNil(calc(skMax: 0))
        XCTAssertNil(calc(skMax: -50))
        XCTAssertNil(calc(skMax: 500, skMin: 0))
        XCTAssertNil(calc(skMax: .infinity))
        XCTAssertNil(calc(kva: .nan))
        XCTAssertNil(calc(kva: 1e308))                       // ara işlemde taşar → sonsuz akım
        XCTAssertNil(calc(skMax: 1e-320))                    // empedans taşar → sıfır akım
        XCTAssertNil(calc(cable: ShortCircuitCable(material: .copper, insulation: .pvc, phaseSection: 95, peSection: 95, length: .infinity, reactancePerKm: 0.08)))
    }

    func testRejectsNonPhysicalInputs() {
        // 630 kVA, uk %6 → Pk < 37,8 kW olmalı
        XCTAssertEqual(ShortCircuitEngine.maximumLoadLossKW(ukPercent: 6, powerKVA: 630), 37.8, accuracy: 1e-9)
        XCTAssertNil(calc(pk: 100))
        XCTAssertNil(calc(pk: 37.8))
        XCTAssertNotNil(calc(pk: 37.7))
        // AG dışı gerilim: IEC 60909 Tablo 1 AG c değerleri uygulanamaz
        XCTAssertNil(calc(voltage: 6300))
        XCTAssertNil(calc(voltage: 50))
        // Sk" min > Sk" maks
        XCTAssertNil(calc(skMax: 100, skMin: 500))
        // Standart dışı kesit
        XCTAssertNil(calc(cable: ShortCircuitCable(material: .copper, insulation: .pvc, phaseSection: 17, peSection: 16, length: 10, reactancePerKm: 0.08)))
        XCTAssertNil(calc(cable: ShortCircuitCable(material: .aluminum, insulation: .pvc, phaseSection: 4, peSection: 4, length: 10, reactancePerKm: 0.08)))
    }

    func testMinimumAlwaysBelowMaximum() throws {
        let r = try XCTUnwrap(calc(kva: 400, uk: 4, pk: 4.6, skMax: 350, skMin: 150, cable: ShortCircuitCable(
            material: .copper, insulation: .pvc, phaseSection: 16, peSection: 16, length: 80, reactancePerKm: 0.08)))
        XCTAssertLessThan(r.ik1Min, r.ik1Max)
        XCTAssertLessThan(r.ik1Max, r.ik3Max)
    }

    func testConductorResistanceIEC60228() throws {
        // Cu 10 mm²: 1,83 Ω/km → 100 m = 0,183 Ω @20 °C; 160 °C → × 1,56 = 0,28548 Ω
        XCTAssertEqual(try XCTUnwrap(ShortCircuitEngine.conductorResistance(material: .copper, section: 10, length: 100, temperature: 20)), 0.183, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(ShortCircuitEngine.conductorResistance(material: .copper, section: 10, length: 100, temperature: 160)), 0.28548, accuracy: 1e-9)
        XCTAssertEqual(ShortCircuitEngine.resistance20PerKm(material: .aluminum, section: 95), 0.320)
        XCTAssertNil(ShortCircuitEngine.resistance20PerKm(material: .copper, section: 17))
    }

    func testNetworkImpedance() {
        // Z = 1,1 × 400² / 500e6 = 0,000352 Ω; X = 0,995 Z; R = 0,1 X
        let z = ShortCircuitEngine.networkImpedance(shortCircuitPowerMVA: 500, voltage: 400)
        XCTAssertEqual(z.x, 0.00035024, accuracy: 1e-9)
        XCTAssertEqual(z.r, 0.000035024, accuracy: 1e-10)
    }

    func testTransformerLossSplit() {
        // 630 kVA, uk %6: Z = 0,015238 Ω; Pk 6,5 kW → R = 6500×400²/630000² = 0,0026203 Ω
        let z = ShortCircuitEngine.transformerImpedance(ukPercent: 6, loadLossKW: 6.5, voltage: 400, powerKVA: 630)
        XCTAssertEqual(z.magnitude, 0.0152381, accuracy: 1e-6)
        XCTAssertEqual(z.r, 0.0026203, accuracy: 1e-6)
    }
}

import XCTest
@testable import ElecCalc

final class BreakerSelectionEngineTests: XCTestCase {

    func testLoadCurrent_threePhase() {
        // Ib = P(kW)×1000 / (√3 × U × cosφ) = 30×1000 / (√3 × 400 × 0.85)
        let expected = 30.0 * 1000.0 / (sqrt(3.0) * 400.0 * 0.85)
        let result = BreakerSelectionEngine.loadCurrent(powerKW: 30, voltage: 400, cosPhi: 0.85, isThreePhase: true)
        XCTAssertEqual(result, expected, accuracy: 1e-6)
    }

    func testLoadCurrent_singlePhase() {
        // Ib = P(kW)×1000 / (U × cosφ) = 5×1000 / (230 × 0.9)
        let expected = 5.0 * 1000.0 / (230.0 * 0.9)
        let result = BreakerSelectionEngine.loadCurrent(powerKW: 5, voltage: 230, cosPhi: 0.9, isThreePhase: false)
        XCTAssertEqual(result, expected, accuracy: 1e-6)
    }

    func testRecommendedMCB_45A() {
        // 45A → ilk MCB ≥ 45 = 50A
        let mcb = BreakerSelectionEngine.recommendedMCB(loadCurrent: 45)
        XCTAssertEqual(mcb, 50)
    }

    func testRecommendedMCB_exceeds() {
        // 70A → MCB max 63A, nil döner
        let mcb = BreakerSelectionEngine.recommendedMCB(loadCurrent: 70)
        XCTAssertNil(mcb)
    }

    func testRecommendedMCCB_45A() {
        // 45A → ilk MCCB ≥ 45 = 50A
        let mccb = BreakerSelectionEngine.recommendedMCCB(loadCurrent: 45)
        XCTAssertEqual(mccb, 50)
    }

    func testRecommendedMCCB_500A() {
        // 500A → MCCB 500A
        let mccb = BreakerSelectionEngine.recommendedMCCB(loadCurrent: 500)
        XCTAssertEqual(mccb, 500)
    }

    func testRecommendedFuse_45A() {
        // 45A → ilk sigorta ≥ 45 = 50A
        let fuse = BreakerSelectionEngine.recommendedFuse(loadCurrent: 45)
        XCTAssertEqual(fuse, 50)
    }

    func testProtection_ok() {
        // Ib=45, In=50, Iz=57 → 45 ≤ 50 ≤ 57 → true
        XCTAssertTrue(BreakerSelectionEngine.checkProtection(loadCurrent: 45, breakerRating: 50, cableAmpacity: 57))
    }

    func testProtection_fail_breaker_exceeds_cable() {
        // Ib=45, In=63, Iz=57 → 63 > 57 → false
        XCTAssertFalse(BreakerSelectionEngine.checkProtection(loadCurrent: 45, breakerRating: 63, cableAmpacity: 57))
    }

    func testFuseProtection_ok() {
        // Ib=40, In=50, Iz=60 → 1.6×50=80 ≤ 1.45×60=87 → true
        XCTAssertTrue(BreakerSelectionEngine.checkFuseProtection(loadCurrent: 40, fuseRating: 50, cableAmpacity: 60))
    }

    func testFuseProtection_fail_thermalCondition() {
        // Ib=40, In=50, Iz=50: MCB için uygun olurdu ama sigortada
        // 1.6×50=80 > 1.45×50=72.5 → false (I₂ ≤ 1.45×Iz sağlanmaz)
        XCTAssertFalse(BreakerSelectionEngine.checkFuseProtection(loadCurrent: 40, fuseRating: 50, cableAmpacity: 50))
        XCTAssertTrue(BreakerSelectionEngine.checkProtection(loadCurrent: 40, breakerRating: 50, cableAmpacity: 50))
    }

    func testFuseProtection_fail_overload() {
        // Ib=55 > In=50 → false
        XCTAssertFalse(BreakerSelectionEngine.checkFuseProtection(loadCurrent: 55, fuseRating: 50, cableAmpacity: 100))
    }
}

// MARK: - F2 koruma kontrolü

final class ProtectionCheckTests: XCTestCase {
    typealias E = BreakerSelectionEngine

    func testConventionalTrippingFactors() {
        // IEC 60898-1 Tablo 7, IEC 60947-2 Tablo 6, IEC 60269-1 gG
        XCTAssertEqual(E.conventionalTrippingFactor(device: .mcbC, rating: 16), 1.45)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .mccb, rating: 250), 1.30)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 2), 2.1)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 4), 2.1)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 6), 1.9)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 10), 1.9)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 16), 1.6)
        XCTAssertEqual(E.conventionalTrippingFactor(device: .fuseGG, rating: 630), 1.6)
    }

    func testSmallFuseUsesHigherFusingCurrent() {
        // 10 A gG: I₂ = 1,9 × 10 = 19 A. Iz 12 A → 1,45 × 12 = 17,4 < 19 → sağlanmaz (eski 1,6 kuralı geçirirdi)
        XCTAssertFalse(E.checkFuseProtection(loadCurrent: 8, fuseRating: 10, cableAmpacity: 12))
        // Iz 13,2 A → 19,14 ≥ 19 → sağlanır
        XCTAssertTrue(E.checkFuseProtection(loadCurrent: 8, fuseRating: 10, cableAmpacity: 13.2))
    }

    func testInstantaneousTripCurrent() {
        // IEC 60898-1 Tablo 2/7: B 5·In, C 10·In, D 20·In; MCCB 1,2 × Ii
        XCTAssertEqual(E.instantaneousTripCurrent(device: .mcbB, rating: 16, instantaneousSetting: nil), 80)
        XCTAssertEqual(E.instantaneousTripCurrent(device: .mcbC, rating: 16, instantaneousSetting: nil), 160)
        XCTAssertNil(E.instantaneousTripCurrent(device: .mcbD, rating: 16, instantaneousSetting: nil), "D: üretici değeri yoksa tek Ia yok")
        XCTAssertEqual(E.instantaneousTripCurrent(device: .mcbD, rating: 16, instantaneousSetting: nil, dUpperMultiple: 20), 320)
        XCTAssertEqual(E.instantaneousTripCurrent(device: .mccb, rating: 250, instantaneousSetting: 2500)!, 3000, accuracy: 1e-9)
        XCTAssertNil(E.instantaneousTripCurrent(device: .mccb, rating: 250, instantaneousSetting: nil))
        XCTAssertNil(E.instantaneousTripCurrent(device: .fuseGG, rating: 63, instantaneousSetting: nil))
    }

    func testDisconnectionVerdictFollowsContract() {
        // C63 → Ia = 630 A
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 1000, basis: .calculated), .satisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 630, basis: .calculated), .satisfied)
        // Tahmin yeterli görünse de doğrulanamaz
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 1000, basis: .estimated), .unverifiable(.estimatedMinimum))
        // ELC-028: tahmin her iki yönde doğrulanamaz (sıcak R20 varsayımı Sk etkisini tersine çevirebilir)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 600, basis: .estimated), .unverifiable(.estimatedMinimum))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 629.9, basis: .calculated), .notSatisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .fuseGG, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: 5000, basis: .calculated), .unverifiable(.needsFuseCurve))
        XCTAssertEqual(E.disconnectionVerdict(device: .mccb, systemVoltage: 400, rating: 250, instantaneousSetting: nil, ik1Min: 5000, basis: .calculated), .unverifiable(.missingInstantaneousSetting))
        // MCCB Ii 2500 → 3000 A
        XCTAssertEqual(E.disconnectionVerdict(device: .mccb, systemVoltage: 400, rating: 250, instantaneousSetting: 2500, ik1Min: 2900, basis: .calculated), .notSatisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mccb, systemVoltage: 400, rating: 250, instantaneousSetting: 2500, ik1Min: 3100, basis: .calculated), .satisfied)
    }

    func testAdiabaticKMatchesIEC60949Formula() {
        // k = K·√ln(1 + (θf − θi)/(β + θi)); Cu K 226 β 234,5; Al K 148 β 228
        func k(_ K: Double, _ beta: Double, _ ti: Double, _ tf: Double) -> Double {
            K * sqrt(log(1 + (tf - ti) / (beta + ti)))
        }
        let cases: [(ConductorMaterial, InsulationType, Double, Double)] = [
            (.copper, .pvc, 95, k(226, 234.5, 70, 160)),
            (.copper, .pvc, 400, k(226, 234.5, 70, 140)),
            (.copper, .xlpe, 95, k(226, 234.5, 90, 250)),
            (.aluminum, .pvc, 95, k(148, 228, 70, 160)),
            (.aluminum, .pvc, 400, k(148, 228, 70, 140)),
            (.aluminum, .xlpe, 95, k(148, 228, 90, 250)),
        ]
        for (m, i, s, expected) in cases {
            XCTAssertEqual(E.adiabaticK(material: m, insulation: i, section: s), expected, accuracy: 0.7, "\(m) \(i) \(s)")
        }
        XCTAssertEqual(E.adiabaticK(material: .copper, insulation: .pvc, section: 300), 115)
        XCTAssertEqual(E.adiabaticK(material: .aluminum, insulation: .pvc, section: 300), 76)
    }

    func testThermalCheckComparesBothConductors() {
        // Cu XLPE 95/50: (143·95)² = 184 552 225 A²s, (143·50)² = 51 122 500 A²s
        let ok = E.thermalCheck(material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 50, letThroughI2t: 50_000_000)
        XCTAssertEqual(ok.withstandPhase, 184_552_225, accuracy: 1e-3)
        XCTAssertEqual(ok.withstandPE, 51_122_500, accuracy: 1e-3)
        XCTAssertEqual(ok.verdict, .satisfied)
        // PE sınırı aşılıyor (faz yetse de)
        XCTAssertEqual(E.thermalCheck(material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 50, letThroughI2t: 60_000_000).verdict, .notSatisfied)
        XCTAssertEqual(E.thermalCheck(material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 50, letThroughI2t: nil).verdict, .unverifiable(.needsLetThrough))
        // PVC 400/240: faz k 103, PE k 115
        let pvc = E.thermalCheck(material: .copper, insulation: .pvc, phaseSection: 400, peSection: 240, letThroughI2t: nil)
        XCTAssertEqual(pvc.kPhase, 103)
        XCTAssertEqual(pvc.kPE, 115)
    }

    func testBreakingCapacityNeverPassesOnEstimate() {
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: 9_000, estimatedMaximum: 20_000), .satisfied)
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: 10_000, estimatedMaximum: 20_000), .satisfied)
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: 12_000, estimatedMaximum: 5_000), .notSatisfied)
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: nil, estimatedMaximum: 8_000), .unverifiable(.needsVerifiedMaximum))
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: nil, estimatedMaximum: 10_963.5), .unverifiable(.estimateExceedsCapacity))
    }

    func testF1FullCaseWithC63() throws {
        // F1 tam vaka: 630 kVA, uk %6, Pk 6,5 kW, Sk" 500/250 MVA, Cu XLPE 95/50, 50 m, ±%6 → Ik1 min 3489,4 A (calculated)
        let r = try XCTUnwrap(ShortCircuitEngine.calculate(
            voltage: 400, transformerKVA: 630, ukPercent: 6, loadLossKW: 6.5,
            networkMVAMax: 500, networkMVAMin: 250, tolerance: .plus6,
            cable: ShortCircuitCable(material: .copper, insulation: .xlpe, phaseSection: 95, peSection: 50, length: 50, reactancePerKm: 0.08)
        ))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 63, instantaneousSetting: nil, ik1Min: r.ik1Min, basis: r.minimumBasis), .satisfied)
        // D125 → 20·In 2500 A ≤ 3489 A < 50·In 6250 A: üretici sınırı yoksa doğrulanamadı (ELC-049 P1), 20 girilirse uygun
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 125, instantaneousSetting: nil, ik1Min: r.ik1Min, basis: r.minimumBasis), .unverifiable(.needsDUpperLimit))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 125, instantaneousSetting: nil, dUpperMultiple: 20, ik1Min: r.ik1Min, basis: r.minimumBasis), .satisfied)
        // D200 IEC 60898-1 kapsamı dışı (In > 125 A) → doğrulanamadı (ELC-034)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 200, instantaneousSetting: nil, ik1Min: r.ik1Min, basis: r.minimumBasis), .unverifiable(.outsideMcbScope))
        // Icu 10 kA < tahmini Ik3 maks 10,96 kA → doğrulanamadı + uyarı
        XCTAssertEqual(E.breakingCapacityVerdict(capacity: 10_000, verifiedMaximum: nil, estimatedMaximum: r.ik3Max), .unverifiable(.estimateExceedsCapacity))
    }

    // MARK: ELC-049 regresyonları

    func testSpecialTypeDNeedsManufacturerUpperLimit() {
        // Codex vakası: D40, Ik1 min 1023,28 A. Standart D 800 A, özel D 50·In = 2000 A
        let ik1 = 1023.28
        XCTAssertNil(E.instantaneousTripCurrent(device: .mcbD, rating: 40, instantaneousSetting: nil))
        XCTAssertEqual(E.dTripBand(rating: 40), 400...2000)
        XCTAssertEqual(E.instantaneousTripCurrent(device: .mcbD, rating: 40, instantaneousSetting: nil, dUpperMultiple: 50), 2000)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: ik1, basis: .calculated), .unverifiable(.needsDUpperLimit))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, dUpperMultiple: 20, ik1Min: ik1, basis: .calculated), .satisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, dUpperMultiple: 50, ik1Min: ik1, basis: .calculated), .notSatisfied)
        // ELC-055: bant girilebilen üretici aralığıyla (10–50·In) aynı. Altı her D için sağlanmaz, 50·In ve üstü sağlanır
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 399, basis: .calculated), .notSatisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 601.0442, basis: .calculated), .unverifiable(.needsDUpperLimit))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, dUpperMultiple: 15, ik1Min: 601.0442, basis: .calculated), .satisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 3000, basis: .estimated), .unverifiable(.estimatedMinimum))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 2000, basis: .calculated), .satisfied)
        // ELC-059: 10·In açık alt sınır. Boş D'de Ik1 min = 400 A (tam 10·In) sağlanmaz; 400,01 A doğrulanamadı
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 400, basis: .calculated), .notSatisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: 400.01, basis: .calculated), .unverifiable(.needsDUpperLimit))
        // Aralık dışı üretici değeri (10, 60) yeşil karar üretmez: band ile ihtiyatlı karar
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, dUpperMultiple: 10, ik1Min: 400, basis: .calculated), .notSatisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 400, rating: 40, instantaneousSetting: nil, dUpperMultiple: 60, ik1Min: 2400, basis: .calculated), .satisfied)
        XCTAssertFalse(E.isValidDUpperMultiple(10))
        XCTAssertTrue(E.isValidDUpperMultiple(10.01))
        XCTAssertTrue(E.isValidDUpperMultiple(50))
        XCTAssertFalse(E.isValidDUpperMultiple(50.01))
        XCTAssertEqual(E.dTripBandText(rating: 40), "10 × In < Ia ≤ 50 × In (400 A < Ia ≤ 2000 A)".replacingOccurrences(of: "2000", with: 2000.0.formatted2))
        // B/C etkilenmez
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 40, instantaneousSetting: nil, ik1Min: ik1, basis: .calculated), .satisfied)
    }

    @MainActor
    func testShortCircuitScreenRejectsOutOfRangeDLimit() {
        let vm = ShortCircuitViewModel()
        vm.deviceChoice = .mcbD
        XCTAssertTrue(vm.isDUpperMultipleValid)
        vm.dUpperMultipleText = "60"
        XCTAssertFalse(vm.isDUpperMultipleValid)
        vm.dUpperMultipleText = "50"
        XCTAssertTrue(vm.isDUpperMultipleValid)
        // ELC-059: 10·In açık sınır (Tablo 7 d: 10·In'de 0,1 s içinde açmaz)
        vm.dUpperMultipleText = "10"
        XCTAssertFalse(vm.isDUpperMultipleValid)
        vm.dUpperMultipleText = "10,5"
        XCTAssertTrue(vm.isDUpperMultipleValid)
        vm.deviceChoice = .mcbC
        vm.dUpperMultipleText = "60"
        XCTAssertTrue(vm.isDUpperMultipleValid, "Gizli alan hesabı engellememeli")
    }

    // MARK: ELC-034 regresyonları

    func testMcbOutsideStandardScopeIsUnverifiable() {
        // IEC 60898-1: ≤ 440 V fazlar arası, In ≤ 125 A. Sınırlar dahil, dışı doğrulanamadı (yeşil de kırmızı da değil)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 440, rating: 125, instantaneousSetting: nil, ik1Min: 5000, basis: .calculated), .satisfied)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 690, rating: 16, instantaneousSetting: nil, ik1Min: 5000, basis: .calculated), .unverifiable(.outsideMcbScope))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbB, systemVoltage: 400, rating: 160, instantaneousSetting: nil, ik1Min: 5000, basis: .calculated), .unverifiable(.outsideMcbScope))
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbD, systemVoltage: 690, rating: 160, instantaneousSetting: nil, ik1Min: 100, basis: .calculated), .unverifiable(.outsideMcbScope))
        // MCCB ve gG bu kapsamdan etkilenmez
        XCTAssertEqual(E.disconnectionVerdict(device: .mccb, systemVoltage: 690, rating: 250, instantaneousSetting: 2500, ik1Min: 3100, basis: .calculated), .satisfied)
        XCTAssertTrue(E.isWithinMcbScope(device: .fuseGG, systemVoltage: 690, rating: 400))
    }

    // MARK: ELC-028 regresyonları

    func testEstimatedBelowThresholdIsUnverifiable() throws {
        // Codex senaryosu: Sk" maks 500, min yok; C16; Cu XLPE 2,5/2,5 mm², 60 m → Ik1 min ≈ 128,29 A < Ia 160 A
        // Sıcak R20 varsayımı nedeniyle tahmin gerçek minimumun alt sınırı değil → "sağlanmıyor" denemez
        let r = try XCTUnwrap(ShortCircuitEngine.calculate(
            voltage: 400, transformerKVA: 630, ukPercent: 6, loadLossKW: 6.5,
            networkMVAMax: 500, networkMVAMin: nil, tolerance: .plus6,
            cable: ShortCircuitCable(material: .copper, insulation: .xlpe, phaseSection: 2.5, peSection: 2.5, length: 60, reactancePerKm: 0.08)
        ))
        XCTAssertEqual(r.ik1Min, 128.29, accuracy: 0.01)
        XCTAssertEqual(r.minimumBasis, .estimated)
        XCTAssertEqual(E.disconnectionVerdict(device: .mcbC, systemVoltage: 400, rating: 16, instantaneousSetting: nil, ik1Min: r.ik1Min, basis: r.minimumBasis), .unverifiable(.estimatedMinimum))
    }

    private func demoViewModel() -> ShortCircuitViewModel {
        let vm = ShortCircuitViewModel()
        vm.transformerPowerText = "630"
        vm.ukPercentText = "6"
        vm.loadLossText = "6,5"
        vm.networkMaxText = "500"
        vm.networkMinText = "250"
        vm.tolerance = .plus6
        vm.phaseSectionText = "95"
        vm.peSectionText = "50"
        vm.cableLengthText = "50"
        return vm
    }

    func testBreakingCapacityUsesCableOriginCurrent() throws {
        // Kablo sonu Ik3 maks 10,96 kA; cihaz kablo başında: kablosuz Ik3 maks 16,13 kA
        let vm = demoViewModel()
        vm.deviceChoice = .mcbC
        vm.ratingText = "63"
        vm.breakingCapacityText = "12"
        vm.calculate()
        let p = try XCTUnwrap(vm.protection)
        XCTAssertEqual(p.originIk3Max, 16133.025, accuracy: 1e-2)
        XCTAssertEqual(p.breaking, .unverifiable(.estimateExceedsCapacity))
        XCTAssertEqual(p.disconnection, .satisfied)
    }

    func testHiddenMCCBSettingDoesNotBlockOtherDevices() {
        let vm = demoViewModel()
        vm.deviceChoice = .mccb
        vm.ratingText = "250"
        vm.instantaneousSettingText = "abc"
        XCTAssertFalse(vm.canCalculate)
        vm.deviceChoice = .mcbC
        XCTAssertTrue(vm.canCalculate)
        vm.calculate()
        XCTAssertNotNil(vm.protection)
    }
}

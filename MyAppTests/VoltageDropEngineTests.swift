import XCTest
@testable import ElecCalc

final class VoltageDropEngineTests: XCTestCase {

    // Referans değerler elle hesaplandı (ρ70: Cu=0.0210, Al=0.0336 Ω·mm²/m)

    func testVoltageDrop_singlePhase_copper() {
        // ΔV = (k × ρ × L × I) / S = (2 × 0.0210 × 50 × 20) / 6 = 7.0 V
        let result = VoltageDropEngine.voltageDrop(
            current: 20, length: 50, crossSection: 6,
            material: .copper, phaseConfig: .singlePhase
        )
        XCTAssertEqual(result, 7.0, accuracy: 1e-6)
    }

    func testVoltageDrop_threePhase_aluminum() {
        // ΔV = (√3 × 0.0336 × 100 × 50) / 35 = 8.31384 V
        let result = VoltageDropEngine.voltageDrop(
            current: 50, length: 100, crossSection: 35,
            material: .aluminum, phaseConfig: .threePhase
        )
        XCTAssertEqual(result, 8.31384, accuracy: 1e-4)
    }

    func testVoltageDropPercent() {
        // %ΔV = (6.9 / 230) × 100 = 3.0
        XCTAssertEqual(VoltageDropEngine.voltageDropPercent(voltageDrop: 6.9, systemVoltage: 230.0), 3.0, accuracy: 1e-6)
    }

    func testPercentFormattingRespectsLocalePlacement() {
        let value = 1.351

        XCTAssertEqual(value.formattedPercent(locale: Locale(identifier: "tr_TR")), "%1,351")
        XCTAssertEqual(value.formattedPercent(locale: Locale(identifier: "de_DE")), "1,351 %")
        XCTAssertEqual(value.formattedPercent(locale: Locale(identifier: "en_US")), "1.351%")
    }

    func testMaxLength() {
        // L_max = (ΔV_max × S) / (k × ρ × I) = (6.9 × 6) / (2 × 0.0210 × 20) = 49.2857 m
        let result = VoltageDropEngine.maxLength(
            current: 20, crossSection: 6, material: .copper,
            systemVoltage: 230, maxDropPercent: 3, phaseConfig: .singlePhase
        )
        XCTAssertEqual(result, 49.2857, accuracy: 1e-3)
    }

    func testRoundTrip_dropAtMaxLengthEqualsLimit() {
        // maxLength'te hesaplanan düşüm tam olarak izin verilen sınıra eşit olmalı
        let length = VoltageDropEngine.maxLength(
            current: 32, crossSection: 10, material: .copper,
            systemVoltage: 400, maxDropPercent: 5, phaseConfig: .threePhase
        )
        let drop = VoltageDropEngine.voltageDrop(
            current: 32, length: length, crossSection: 10,
            material: .copper, phaseConfig: .threePhase
        )
        XCTAssertEqual(drop, 400 * 0.05, accuracy: 1e-9)
    }

    // MARK: Reaktans (IEC 60364-5-52 Ek G)

    func testReactiveDrop_threePhase() {
        // ΔU = √3 · 80 · 65 · (0,021·0,85/35 + 0,00008·0,5268) = 4,972963 V
        let drop = VoltageDropEngine.voltageDrop(
            current: 80, length: 65, crossSection: 35, material: .copper, phaseConfig: .threePhase,
            powerFactor: 0.85, reactancePerKm: 0.08
        )
        XCTAssertEqual(drop, 4.972963, accuracy: 1e-6)
    }

    func testUnityPowerFactorIgnoresReactance() {
        // cosφ = 1 → sinφ = 0: eski omik formül (√3·ρ·L·I/S = 5,403999 V)
        let drop = VoltageDropEngine.voltageDrop(
            current: 80, length: 65, crossSection: 35, material: .copper, phaseConfig: .threePhase,
            powerFactor: 1, reactancePerKm: 0.08
        )
        XCTAssertEqual(drop, sqrt(3.0) * 0.021 * 65 * 80 / 35, accuracy: 1e-9)
    }

    func testMaxLengthWithReactanceRoundTrips() {
        let length = VoltageDropEngine.maxLength(
            current: 120, crossSection: 50, material: .aluminum, systemVoltage: 400, maxDropPercent: 3,
            phaseConfig: .threePhase, powerFactor: 0.8, reactancePerKm: 0.08
        )
        let drop = VoltageDropEngine.voltageDrop(
            current: 120, length: length, crossSection: 50, material: .aluminum, phaseConfig: .threePhase,
            powerFactor: 0.8, reactancePerKm: 0.08
        )
        XCTAssertEqual(drop, 12, accuracy: 1e-9)
    }

    // ELC-035: cosφ ya da x değişince eski sonuç (ve kopyalama/paylaşma kartı) ekranda kalmamalı
    func testViewModelClearsResultWhenInputChanges() {
        let vm = VoltageDropViewModel()
        vm.currentText = "80"; vm.lengthText = "65"; vm.crossSectionText = "35"
        vm.voltageText = "400"; vm.phaseConfig = .threePhase
        vm.calculate()
        XCTAssertEqual(vm.voltageDrop!, 4.972963, accuracy: 1e-6)
        vm.powerFactorText = "1"
        XCTAssertNil(vm.voltageDrop)
        XCTAssertFalse(vm.hasCalculated)
        vm.calculate()
        XCTAssertEqual(vm.voltageDrop!, 5.404, accuracy: 1e-3)   // √3·80·65·0,021/35
        vm.reactancePerKmText = "0,1"
        XCTAssertNil(vm.voltageDropPercent)
    }
}

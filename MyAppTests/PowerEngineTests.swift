import XCTest
@testable import ElecCalc

final class PowerEngineTests: XCTestCase {

    func testApparentPower() {
        // S = V × I = 230 × 10 = 2300 VA
        XCTAssertEqual(PowerEngine.apparentPower(voltage: 230.0, current: 10.0), 2300.0, accuracy: 1e-9)
    }

    func testActivePower() {
        // P = S × cosφ = 2300 × 0.85 = 1955 W
        XCTAssertEqual(PowerEngine.activePower(apparentPower: 2300.0, powerFactor: 0.85), 1955.0, accuracy: 1e-9)
    }

    func testReactivePower() {
        // Q = S × sinφ, cosφ=0.8 → sinφ=0.6 → Q = 1000 × 0.6 = 600 VAR
        XCTAssertEqual(PowerEngine.reactivePower(apparentPower: 1000.0, powerFactor: 0.8), 600.0, accuracy: 1e-6)
    }

    func testPowerFactor() {
        // cosφ = P / S = 800 / 1000 = 0.8
        XCTAssertEqual(PowerEngine.powerFactor(activePower: 800.0, apparentPower: 1000.0), 0.8, accuracy: 1e-9)
    }

    func testApparentPowerFromPQ() {
        // S = √(P² + Q²) = √(300² + 400²) = 500
        XCTAssertEqual(PowerEngine.apparentPowerFromPQ(activePower: 300.0, reactivePower: 400.0), 500.0, accuracy: 1e-9)
    }

    func testThreePhaseApparentPower() {
        // S = √3 × 400 × 10 = 6928.203 VA
        XCTAssertEqual(PowerEngine.threePhaseApparentPower(lineVoltage: 400.0, lineCurrent: 10.0), 6928.203, accuracy: 1e-2)
    }

    func testThreePhaseActivePower() {
        // P = √3 × 400 × 10 × 0.85 = 5888.973 W
        XCTAssertEqual(PowerEngine.threePhaseActivePower(lineVoltage: 400.0, lineCurrent: 10.0, powerFactor: 0.85), 5888.973, accuracy: 1e-2)
    }

    func testCurrentFromApparentPower_threePhase() {
        // I = S / (√3 × U) = 100000 / (√3 × 400) = 144.338 A
        let result = PowerEngine.currentFromApparentPower(apparentPower: 100_000, voltage: 400, isThreePhase: true)
        XCTAssertEqual(result, 144.338, accuracy: 1e-2)
    }

    func testCurrentFromApparentPower_singlePhase() {
        // I = S / U = 10000 / 230 = 43.478 A
        let result = PowerEngine.currentFromApparentPower(apparentPower: 10_000, voltage: 230, isThreePhase: false)
        XCTAssertEqual(result, 43.478, accuracy: 1e-2)
    }
}

final class PowerCurrentFromPowerTests: XCTestCase {

    func testThreePhaseFromMVA() {
        // Müşteri vakası: 2 MVA, 400 V, 3 faz → I = 2e6 / (√3 × 400) ≈ 2886,75 A
        let i = PowerEngine.current(power: 2, unit: .MVA, voltage: 400, powerFactor: 0.5, isThreePhase: true)
        XCTAssertEqual(i, 2_000_000 / (sqrt(3.0) * 400), accuracy: 1e-9)
        XCTAssertEqual(i, 2886.751, accuracy: 1e-3)
    }

    func testThreePhaseFromKWUsesPowerFactor() {
        // I = P / (√3 × U × cosφ) = 100000 / (√3 × 400 × 0.8)
        let i = PowerEngine.current(power: 100, unit: .kW, voltage: 400, powerFactor: 0.8, isThreePhase: true)
        XCTAssertEqual(i, 100_000 / (sqrt(3.0) * 400 * 0.8), accuracy: 1e-9)
    }

    func testSinglePhaseFromKW() {
        // I = 2300 / (230 × 1) = 10 A
        XCTAssertEqual(PowerEngine.current(power: 2.3, unit: .kW, voltage: 230, powerFactor: 1, isThreePhase: false), 10, accuracy: 1e-9)
    }

    func testApparentUnitIgnoresPowerFactor() {
        let a = PowerEngine.current(power: 50, unit: .kVA, voltage: 400, powerFactor: 0.3, isThreePhase: true)
        let b = PowerEngine.current(power: 50, unit: .kVA, voltage: 400, powerFactor: 1, isThreePhase: true)
        XCTAssertEqual(a, b, accuracy: 1e-9)
    }

    func testMWMultiplier() {
        XCTAssertEqual(
            PowerEngine.current(power: 1, unit: .MW, voltage: 400, powerFactor: 1, isThreePhase: true),
            PowerEngine.current(power: 1000, unit: .kW, voltage: 400, powerFactor: 1, isThreePhase: true),
            accuracy: 1e-9
        )
    }
}

final class LocalizedInputParsingTests: XCTestCase {

    func testDecimalSeparators() {
        XCTAssertEqual(Double(localizedInput: "2,5"), 2.5)
        XCTAssertEqual(Double(localizedInput: "2.5"), 2.5)
        XCTAssertEqual(Double(localizedInput: "400"), 400)
    }

    func testFrenchNarrowNoBreakSpaceGrouping() {
        // iPhone Hesap Makinesi / sonuç kartı fr-BE: "2 886,75" (U+202F)
        XCTAssertEqual(Double(localizedInput: "2\u{202F}886,75"), 2886.75)
        XCTAssertEqual(Double(localizedInput: "2\u{202F}886"), 2886)
        XCTAssertEqual(Double(localizedInput: "2\u{00A0}886"), 2886)
        XCTAssertEqual(Double(localizedInput: " 2 886 "), 2886)
    }

    func testMixedGroupingSeparators() {
        XCTAssertEqual(Double(localizedInput: "2.886,75"), 2886.75)   // tr/de
        XCTAssertEqual(Double(localizedInput: "2,886.75"), 2886.75)   // en
        XCTAssertEqual(Double(localizedInput: "1.234.567"), 1_234_567)
        XCTAssertEqual(Double(localizedInput: "1,234,567"), 1_234_567)
        XCTAssertEqual(Double(localizedInput: "2'886.75"), 2886.75)   // CH
    }

    func testSinglePunctuationIsDecimalAndScientificNotationIsPreserved() {
        XCTAssertEqual(Double(localizedInput: "1.234"), 1.234)
        XCTAssertEqual(Double(localizedInput: "1,234"), 1.234)
        XCTAssertEqual(Double(localizedInput: "−,5e2"), -50)
    }

    func testRejectsMalformedThousandsGrouping() {
        for text in ["12 34,5", "1,,234", "1.2.3", "1,23.45", "1,234,567.8.9", "1 234'567", "12\n345", "1.2 34"] {
            XCTAssertNil(Double(localizedInput: text), text)
        }
    }

    func testNegativeAndInvalid() {
        XCTAssertEqual(Double(localizedInput: "-12,5"), -12.5)
        XCTAssertNil(Double(localizedInput: ""))
        XCTAssertNil(Double(localizedInput: "abc"))
        XCTAssertNil(Double(localizedInput: "12 A"))
        XCTAssertNil(Double(localizedInput: "inf"))
    }
}

final class PowerCurrentInputTests: XCTestCase {
    func testCalculatedCurrentClearsWhenPhaseChanges() {
        let model = PowerViewModel()
        model.solveFor = .current
        model.powerUnit = .MVA
        model.powerText = "2"
        model.voltageText = "400"
        model.calculate()
        XCTAssertEqual(model.result, 5000)

        model.isThreePhase = true
        XCTAssertNil(model.result)
        model.calculate()
        XCTAssertEqual(model.result ?? 0, 2886.751, accuracy: 1e-3)
    }
}

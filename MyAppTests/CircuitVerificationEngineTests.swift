import XCTest
import SwiftData
@testable import ElecCalc

final class CircuitVerificationEngineTests: XCTestCase {
    typealias Engine = CircuitVerificationEngine

    private func makeSource(minimum: Double? = 250) -> Engine.Source {
        .init(lineVoltage: 400, transformerKVA: 630, ukPercent: 4, loadLossKW: 6.5,
              networkMaxMVA: 500, networkMinMVA: minimum, tolerance: .plus10)
    }

    private func makeCable(section: Double = 10, length: Double = 60) -> ShortCircuitCable {
        .init(material: .copper, insulation: .pvc, phaseSection: section, peSection: section,
              length: length, reactancePerKm: 0.08)
    }

    private func makeLoad(power: Double = 22, phase: PhaseConfiguration = .threePhase) -> Engine.Load {
        let voltage = phase == .singlePhase ? 400 / sqrt(3.0) : 400
        return .init(current: PowerEngine.current(power: power, unit: .kW, voltage: voltage, powerFactor: 0.85,
                                                  isThreePhase: phase == .threePhase),
                     phase: phase, powerFactor: 0.85, dropLimit: 4)
    }

    private func makeProtection(rating: Double = 40, complete: Bool = false) -> Engine.Protection {
        .init(device: .mcbC, rating: rating, instantaneousSetting: nil,
              breakingCapacity: complete ? 6000 : nil, letThroughI2t: complete ? 100_000 : nil,
              verifiedMaximum: complete ? 5000 : nil)
    }

    private func verify(
        load: Engine.Load? = nil, cable: ShortCircuitCable? = nil,
        ambientTemp: Int = 30, circuitCount: Int = 1, source: Engine.Source? = nil,
        protection: Engine.Protection? = nil
    ) throws -> CircuitVerificationResult {
        try XCTUnwrap(Engine.verify(load: load ?? makeLoad(), cable: cable ?? makeCable(), method: .conduit,
                                    ambientTemp: ambientTemp, circuitCount: circuitCount,
                                    source: source ?? makeSource(), protection: protection ?? makeProtection()))
    }

    func testAIncompleteDeviceDataReturnsPartialVerification() throws {
        let result = try verify()
        XCTAssertEqual(result.status, .partiallyVerified)
        XCTAssertEqual(result.loadCurrent, 37.3580, accuracy: 0.01)
        XCTAssertEqual(result.ampacity, 50)
        XCTAssertEqual(result.conventionalTripCurrent, 58)
        XCTAssertEqual(result.voltageDropPercent, 1.7734, accuracy: 0.0001)
        XCTAssertEqual(result.fault.ik1Min, 601.04, accuracy: 0.01)
        XCTAssertEqual(result.instantaneousTripCurrent, 400)
        XCTAssertEqual(result.fault.ik3Max, 2368.92, accuracy: 0.01)
        XCTAssertEqual(result.overload, .satisfied)
        XCTAssertEqual(result.voltageDrop, .satisfied)
        XCTAssertEqual(result.instantaneous, .satisfied)
        XCTAssertEqual(result.thermal.verdict, .unverifiable(.needsLetThrough))
        XCTAssertEqual(result.breakingCapacity, .unverifiable(.missingBreakingCapacity))
    }

    func testAPlusAllFiveConditionsSatisfied() throws {
        let result = try verify(protection: makeProtection(complete: true))
        XCTAssertEqual(result.status, .satisfied)
        XCTAssertEqual(result.thermal.withstandPhase, 1_322_500)
        XCTAssertEqual(result.thermal.withstandPE, 1_322_500)
        XCTAssertEqual(result.breakingCapacity, .satisfied)
    }

    func testBVoltageDropAndTripThresholdFailuresTakePrecedence() throws {
        let result = try verify(load: makeLoad(power: 9), cable: makeCable(section: 2.5, length: 250),
                                protection: makeProtection(rating: 16))
        XCTAssertEqual(result.status, .notSatisfied)
        XCTAssertEqual(result.loadCurrent, 15.2828, accuracy: 0.01)
        XCTAssertEqual(result.ampacity, 21)
        XCTAssertEqual(result.voltageDropPercent, 11.8822, accuracy: 0.0001)
        XCTAssertEqual(result.fault.ik1Min, 35.94, accuracy: 0.01)
        XCTAssertEqual(result.instantaneousTripCurrent, 160)
        XCTAssertEqual(result.voltageDrop, .notSatisfied)
        XCTAssertEqual(result.instantaneous, .notSatisfied)
        XCTAssertEqual(result.overload, .satisfied)
    }

    func testCAmbientAndGroupingDerateAmpacity() throws {
        let result = try verify(ambientTemp: 40, circuitCount: 2, protection: makeProtection(complete: true))
        XCTAssertEqual(result.ampacity, 34.80, accuracy: 0.01)
        XCTAssertEqual(result.overload, .notSatisfied)
        XCTAssertEqual(result.status, .notSatisfied)
    }

    func testDEstimatedMinimumCannotVerifyInstantaneousTrip() throws {
        let result = try verify(source: makeSource(minimum: nil), protection: makeProtection(complete: true))
        XCTAssertEqual(result.fault.minimumBasis, .estimated)
        XCTAssertEqual(result.instantaneous, .unverifiable(.estimatedMinimum))
        XCTAssertEqual(result.status, .partiallyVerified)
    }

    @MainActor
    func testEParallelRecommendationNeverOverwritesSection() {
        let model = CircuitVerificationViewModel()
        model.form.current = "400"
        model.form.length = "300"
        model.form.dropLimit = "1"
        XCTAssertTrue(model.canSuggest)
        model.suggestSection()
        XCTAssertEqual(model.suggestionWarning, .parallel)
        XCTAssertTrue(model.form.phaseSection.isEmpty)
        model.form.phaseSection = "35"
        model.suggestSection()
        XCTAssertEqual(model.form.phaseSection, "35")

        model.form.current = "25"
        model.form.length = "20"
        model.form.dropLimit = "4"
        model.suggestSection()
        XCTAssertNil(model.suggestionWarning)
        XCTAssertEqual(model.phaseSection, 2.5)
    }

    func testFSinglePhaseAndProtectionValuesMatchDirectEngineCalls() throws {
        let load = makeLoad(power: 4, phase: .singlePhase)
        let source = makeSource()
        let cable = makeCable()
        let result = try verify(load: load, cable: cable, source: source, protection: makeProtection(complete: true))
        let systemVoltage = source.lineVoltage / sqrt(3.0)
        let directDrop = CableSectionEngine.voltageDropPercent(
            current: load.current, length: cable.length, section: cable.phaseSection, material: cable.material,
            voltage: systemVoltage, phaseConfig: .singlePhase, powerFactor: load.powerFactor,
            reactancePerKm: cable.reactancePerKm
        )
        XCTAssertEqual(result.voltageDropPercent, directDrop)
        let fault = try XCTUnwrap(source.fault(cable: cable))
        let origin = try XCTUnwrap(source.fault(cable: nil))
        XCTAssertEqual(result.fault, fault)
        XCTAssertEqual(result.originIk3Max, origin.ik3Max)
        XCTAssertGreaterThan(result.originIk3Max, result.fault.ik3Max)
        XCTAssertEqual(result.instantaneous, BreakerSelectionEngine.disconnectionVerdict(
            device: .mcbC, systemVoltage: 400, rating: 40, instantaneousSetting: nil,
            ik1Min: fault.ik1Min, basis: fault.minimumBasis
        ))
        XCTAssertEqual(result.thermal, BreakerSelectionEngine.thermalCheck(
            material: .copper, insulation: .pvc, phaseSection: 10, peSection: 10, letThroughI2t: 100_000
        ))
        XCTAssertEqual(result.breakingCapacity, BreakerSelectionEngine.breakingCapacityVerdict(
            capacity: 6000, verifiedMaximum: 5000, estimatedMaximum: origin.ik3Max
        ))
    }

    func testUnverifiedCapacityOnlyWarnsUsingFaultCurrentAtDevice() throws {
        let protection = Engine.Protection(device: .mcbC, rating: 40, instantaneousSetting: nil,
                                           breakingCapacity: 6000, letThroughI2t: 100_000, verifiedMaximum: nil)
        let result = try verify(protection: protection)
        XCTAssertLessThan(result.fault.ik3Max, 6000)
        XCTAssertGreaterThan(result.originIk3Max, 6000)
        XCTAssertEqual(result.breakingCapacity, .unverifiable(.estimateExceedsCapacity))
        XCTAssertEqual(result.status, .partiallyVerified)
    }

    func testMCCBSatisfiedThresholdStillLeavesTripTimeOpen() throws {
        // ELC-049 P2: 60 m, MCCB Ir 40 A, Ii 300 A → Ia 360 A ≤ Ik1 min 601,04 A, tüm veriler girili
        let protection = Engine.Protection(device: .mccb, rating: 40, instantaneousSetting: 300,
                                           breakingCapacity: 10_000, letThroughI2t: 100_000, verifiedMaximum: 9000)
        let result = try verify(protection: protection)
        XCTAssertEqual(result.instantaneousTripCurrent ?? 0, 360, accuracy: 1e-9)
        XCTAssertEqual(result.instantaneous, .satisfied)
        XCTAssertTrue(result.requiresTripTimeCheck)
        XCTAssertEqual(result.status, .partiallyVerified)
        XCTAssertNotNil(CircuitVerificationReport.summaryNote(result))
        // MCB'de süre IEC 60898-1 ile sabit: aynı tam veriyle uygun kalır
        XCTAssertFalse(try verify(protection: makeProtection(complete: true)).requiresTripTimeCheck)
    }

    @MainActor
    func testSpecialTypeDBandIsPartialUntilManufacturerLimitEntered() throws {
        // ELC-049 P1: 35 m, D40 → Ik1 min 20·In ile 50·In arasında
        func protection(_ multiple: Double?) -> Engine.Protection {
            .init(device: .mcbD, rating: 40, instantaneousSetting: nil, dUpperMultiple: multiple,
                  breakingCapacity: 10_000, letThroughI2t: 100_000, verifiedMaximum: 9000)
        }
        let cable = makeCable(length: 35)
        let unknown = try verify(cable: cable, protection: protection(nil))
        XCTAssertEqual(unknown.fault.ik1Min, 1023.28, accuracy: 0.01)
        XCTAssertEqual(unknown.instantaneous, .unverifiable(.needsDUpperLimit))
        XCTAssertEqual(unknown.status, .partiallyVerified)
        XCTAssertNil(unknown.instantaneousTripCurrent)
        let form: CircuitVerificationViewModel.Form = {
            var f = CircuitVerificationViewModel.Form(); f.device = .mcbD; f.rating = "40"; return f
        }()
        let trip = CircuitVerificationReport.makeConditions(form: form, result: unknown)
            .first { $0.verdict == unknown.instantaneous }?.detail ?? ""
        XCTAssertTrue(trip.contains(BreakerSelectionEngine.dTripBandText(rating: 40)), trip)
        XCTAssertEqual(try verify(cable: cable, protection: protection(20)).instantaneous, .satisfied)
        let special = try verify(cable: cable, protection: protection(50))
        XCTAssertEqual(special.instantaneousTripCurrent, 2000)
        XCTAssertEqual(special.status, .notSatisfied)
        // ELC-059: 10·In açık sınır → motor tam 10 değerini reddeder
        XCTAssertNil(Engine.verify(load: makeLoad(), cable: cable, method: .conduit, ambientTemp: 30, circuitCount: 1,
                                   source: makeSource(), protection: protection(10)))
        // Ekran da tam 10'u reddeder, 10'un üstünü kabul eder
        let model = CircuitVerificationViewModel()
        model.form.device = .mcbD
        model.form.dUpperMultiple = "10"
        XCTAssertFalse(model.isDUpperMultipleValid)
        model.form.dUpperMultiple = "10,5"
        XCTAssertTrue(model.isDUpperMultipleValid)
        model.form.dUpperMultiple = ""
        XCTAssertTrue(model.isDUpperMultipleValid)
    }

    @MainActor
    func testViewModelValidatesInputsClearsStaleResultAndSavesHistory() throws {
        let model = CircuitVerificationViewModel()
        model.form.inputMode = .power
        model.form.power = "4"
        model.form.phase = .singlePhase
        model.form.insulation = .pvc
        model.form.method = .conduit
        model.form.phaseSection = "10"
        model.form.length = "60"
        model.form.rating = "40"
        model.form.transformerKVA = "630"
        model.form.loadLoss = "6,5"
        model.form.networkMax = "500"
        model.form.networkMin = "250"
        XCTAssertTrue(model.canCalculate)
        model.calculate()
        let result = try XCTUnwrap(model.result)
        XCTAssertEqual(result.loadCurrent, makeLoad(power: 4, phase: .singlePhase).current, accuracy: 1e-9)
        let container = try ModelContainer(for: CalculationRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        model.saveToHistory(modelContext: context)
        let history = try context.fetch(FetchDescriptor<CalculationRecord>())
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.calculationCategory, .circuitVerification)
        XCTAssertEqual(history.first?.resultSummary, result.status.title)

        model.form.material = .aluminum
        model.form.phaseSection = "1,5"
        XCTAssertFalse(model.canCalculate)
        XCTAssertNil(model.result)
        model.form.phaseSection = "16"
        model.form.device = .mccb
        model.form.instantaneousSetting = "-1"
        XCTAssertFalse(model.canCalculate)
        model.form.device = .mcbC
        XCTAssertTrue(model.canCalculate)
        model.form.networkMin = "600"
        XCTAssertFalse(model.canCalculate)
    }
}

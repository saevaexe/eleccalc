import Foundation
import SwiftData

@Observable
final class CircuitVerificationViewModel {
    struct Form: Equatable {
        var inputMode: CableSectionInputMode = .current
        var phase: PhaseConfiguration = .threePhase
        var current = ""
        var power = ""
        var powerUnit: PowerInputUnit = .kW
        var powerFactor = "0,85"
        var material: ConductorMaterial = .copper
        var insulation: InsulationType = .xlpe
        var method: InstallMethod = .air
        var ambientTemp = "30"
        var circuitCount = "1"
        var phaseSection = ""
        var peSection = ""
        var length = ""
        var reactance = "0,08"
        var dropLimit = "4"
        var device: ProtectionDeviceChoice = .mcbC
        var rating = ""
        var instantaneousSetting = ""
        var dUpperMultiple = ""
        var breakingCapacity = ""
        var letThrough = ""
        var voltage = "400"
        var transformerKVA = ""
        var ukPercent = "4"
        var loadLoss = ""
        var networkMax = ""
        var networkMin = ""
        var tolerance: VoltageTolerance = .plus10
        var verifiedMaximum = ""
    }

    enum SuggestionWarning: Equatable {
        case parallel, unavailable
    }

    var form = Form() {
        didSet {
            guard form != oldValue else { return }
            result = nil
            suggestionWarning = nil
            calculationFailed = false
        }
    }
    private(set) var result: CircuitVerificationResult?
    private(set) var suggestionWarning: SuggestionWarning?
    private(set) var calculationFailed = false

    var rating: Double? { positive(form.rating) }
    var capacityKA: Double? { positive(form.breakingCapacity) }
    var verifiedKA: Double? { positive(form.verifiedMaximum) }
    var letThroughI2t: Double? { positive(form.letThrough) }

    /// D tipi üretici ani açma üst sınırı (× In); boş geçerli (bilinmiyor)
    var isDUpperMultipleValid: Bool {
        guard form.device == .mcbD, !isBlank(form.dUpperMultiple) else { return true }
        return positive(form.dUpperMultiple).map(BreakerSelectionEngine.isValidDUpperMultiple) ?? false
    }
    var dropLimit: Double? { positive(form.dropLimit) }

    var powerFactor: Double? {
        guard let value = positive(form.powerFactor), value <= 1 else { return nil }
        return value
    }

    var reactance: Double? {
        guard let value = Double(localizedInput: form.reactance), value >= 0 else { return nil }
        return value
    }

    var lineVoltage: Double? {
        guard let value = positive(form.voltage), ShortCircuitEngine.lowVoltageRange.contains(value) else { return nil }
        return value
    }

    var loadVoltage: Double? {
        lineVoltage.map { CircuitVerificationEngine.loadVoltage(lineVoltage: $0, phase: form.phase) }
    }

    var phaseSection: Double? {
        guard let value = positive(form.phaseSection),
              CableAmpacityEngine.baseAmpacity(
                crossSection: value, material: form.material, insulation: form.insulation, method: form.method
              ) != nil else { return nil }
        return value
    }

    var peSection: Double? {
        if isBlank(form.peSection) { return phaseSection }
        guard let value = positive(form.peSection),
              ShortCircuitEngine.resistance20PerKm(material: form.material, section: value) != nil else { return nil }
        return value
    }

    var ambientTemp: Int? { integer(form.ambientTemp, in: CableAmpacityEngine.sizingTemperatureRange) }
    var circuitCount: Int? { integer(form.circuitCount, in: CableAmpacityEngine.sizingCircuitRange) }

    private var load: CircuitVerificationEngine.Load? {
        guard let loadVoltage, let powerFactor, let dropLimit else { return nil }
        let current: Double
        switch form.inputMode {
        case .current:
            guard let value = positive(form.current) else { return nil }
            current = value
        case .power:
            guard let power = positive(form.power) else { return nil }
            current = PowerEngine.current(
                power: power, unit: form.powerUnit, voltage: loadVoltage, powerFactor: powerFactor,
                isThreePhase: form.phase == .threePhase
            )
        }
        guard current.isFinite, current > 0 else { return nil }
        return .init(current: current, phase: form.phase, powerFactor: powerFactor, dropLimit: dropLimit)
    }

    var ukPercent: Double? {
        guard let value = positive(form.ukPercent), value < 100 else { return nil }
        return value
    }

    var isLoadLossValid: Bool {
        guard !isBlank(form.loadLoss) else { return true }
        guard let loss = positive(form.loadLoss) else { return false }
        guard let ukPercent, let kva = positive(form.transformerKVA) else { return true }
        return loss < ShortCircuitEngine.maximumLoadLossKW(ukPercent: ukPercent, powerKVA: kva)
    }

    var isNetworkMinValid: Bool {
        guard !isBlank(form.networkMin) else { return true }
        guard let min = positive(form.networkMin) else { return false }
        return positive(form.networkMax).map { min <= $0 } ?? true
    }

    private var source: CircuitVerificationEngine.Source? {
        guard let lineVoltage, let kva = positive(form.transformerKVA), let ukPercent,
              isLoadLossValid, isNetworkMinValid, validOptional(form.networkMax) else { return nil }
        return .init(
            lineVoltage: lineVoltage, transformerKVA: kva, ukPercent: ukPercent,
            loadLossKW: positive(form.loadLoss), networkMaxMVA: positive(form.networkMax),
            networkMinMVA: positive(form.networkMin), tolerance: form.tolerance
        )
    }

    private var protection: CircuitVerificationEngine.Protection? {
        let isMCCB = form.device == .mccb
        guard let device = form.device.device, let rating,
              !isMCCB || validOptional(form.instantaneousSetting),
              validOptional(form.breakingCapacity), validOptional(form.letThrough),
              validOptional(form.verifiedMaximum), isDUpperMultipleValid else { return nil }
        let capacity = capacityKA.map { $0 * 1000 }
        let verified = verifiedKA.map { $0 * 1000 }
        guard capacity?.isFinite != false, verified?.isFinite != false else { return nil }
        return .init(
            device: device, rating: rating, instantaneousSetting: isMCCB ? positive(form.instantaneousSetting) : nil,
            dUpperMultiple: form.device == .mcbD ? positive(form.dUpperMultiple) : nil,
            breakingCapacity: capacity, letThroughI2t: letThroughI2t, verifiedMaximum: verified
        )
    }

    var canSuggest: Bool {
        load != nil && positive(form.length) != nil && reactance != nil && ambientTemp != nil && circuitCount != nil
    }

    var canCalculate: Bool {
        canSuggest && phaseSection != nil && peSection != nil && source != nil && protection != nil
    }

    func suggestSection() {
        guard let load, let loadVoltage, let length = positive(form.length), let reactance,
              let ambientTemp, let circuitCount else { return }
        guard let sizing = CableSectionEngine.size(
            current: load.current, length: length, voltage: loadVoltage, maxDropPercent: load.dropLimit,
            material: form.material, phaseConfig: form.phase, insulation: form.insulation, method: form.method,
            ambientTemp: ambientTemp, circuitCount: circuitCount, powerFactor: load.powerFactor, reactancePerKm: reactance
        ) else {
            suggestionWarning = .unavailable
            return
        }
        guard sizing.parallelCount == 1 else {
            suggestionWarning = .parallel
            return
        }
        form.phaseSection = sizing.section.formatted2
        suggestionWarning = nil
    }

    func calculate() {
        guard let load, let phaseSection, let peSection, let length = positive(form.length), let reactance,
              let ambientTemp, let circuitCount, let source, let protection else { return }
        let cable = ShortCircuitCable(
            material: form.material, insulation: form.insulation, phaseSection: phaseSection,
            peSection: peSection, length: length, reactancePerKm: reactance
        )
        result = CircuitVerificationEngine.verify(
            load: load, cable: cable, method: form.method, ambientTemp: ambientTemp,
            circuitCount: circuitCount, source: source, protection: protection
        )
        calculationFailed = result == nil
    }

    func saveToHistory(modelContext: ModelContext) {
        guard let result, let phaseSection, let rating else { return }
        modelContext.insert(CalculationRecord(
            category: .circuitVerification,
            title: CalculationCategory.circuitVerification.title,
            inputSummary: "Ib \(result.loadCurrent.formatted2) A · \(phaseSection.formatted2) mm² · \(form.device.title) \(rating.formatted2) A",
            resultSummary: result.status.title
        ))
    }

    func validOptional(_ text: String) -> Bool { isBlank(text) || positive(text) != nil }

    func positive(_ text: String) -> Double? {
        guard let value = Double(localizedInput: text), value > 0 else { return nil }
        return value
    }

    private func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func integer(_ text: String, in range: ClosedRange<Int>) -> Int? {
        guard let value = positive(text), let integer = Int(exactly: value), range.contains(integer) else { return nil }
        return integer
    }
}

extension CircuitVerificationResult.Status {
    var title: String {
        switch self {
        case .satisfied: return String(localized: "sc.verdict.satisfiedModel")
        case .notSatisfied: return String(localized: "circuit.status.failed")
        case .partiallyVerified: return String(localized: "circuit.status.partial")
        }
    }
}

#if DEBUG
extension CircuitVerificationViewModel {
    func loadScreenshotSample() {
        var sample = Form()
        sample.inputMode = .power
        sample.power = "22"
        sample.insulation = .pvc
        sample.method = .conduit
        sample.phaseSection = "10"
        sample.length = "60"
        sample.rating = "40"
        sample.breakingCapacity = "25"
        sample.letThrough = "80000"
        sample.verifiedMaximum = "18"
        sample.transformerKVA = "630"
        sample.loadLoss = "6,5"
        sample.networkMax = "500"
        sample.networkMin = "250"
        form = sample
        calculate()
    }
}
#endif

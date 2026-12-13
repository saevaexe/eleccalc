import Foundation

/// F4: Devre doğrulama sonucunun ekran kartları ve PDF raporu için tek metin kaynağı.
/// Yeni hesap yapmaz; yalnız `CircuitVerificationResult` ve form girdilerini metne çevirir.
struct CircuitVerificationReport {
    struct Metadata {
        var project: String
        var company: String
        var preparedBy: String
        var date: Date
        var appVersion: String
    }

    struct Condition {
        let title: String
        let verdict: ProtectionVerdict
        let satisfiedKey: String.LocalizationValue
        let detail: String
        let note: String?

        var verdictText: String { verdict.label(satisfiedKey: satisfiedKey) }
        /// Doğrulanamayan koşulda "ne girilmeli", diğerlerinde ek not.
        var guidance: String? { verdict.reasonText ?? note }
    }

    struct Row: Equatable {
        let label: String
        let value: String
    }

    struct InputGroup: Equatable {
        let title: String
        let rows: [Row]
    }

    static let companyKey = "report.company"
    static let preparedByKey = "report.preparedBy"

    let metadata: Metadata
    let status: CircuitVerificationResult.Status
    let summaryNote: String?
    let conditions: [Condition]
    let inputs: [InputGroup]
    let assumptions: String

    init(form: CircuitVerificationViewModel.Form, result: CircuitVerificationResult, metadata: Metadata,
         assumptions: String = String(localized: "assumption.circuitVerification")) {
        self.metadata = metadata
        status = result.status
        summaryNote = Self.summaryNote(result)
        conditions = Self.makeConditions(form: form, result: result)
        inputs = Self.makeInputs(form: form)
        self.assumptions = assumptions
    }

    var title: String { String(localized: "report.title") }

    /// Özet altındaki not: MCCB'de eşik sağlansa da kesme süresi açık (ELC-049 P2)
    static func summaryNote(_ result: CircuitVerificationResult) -> String? {
        result.requiresTripTimeCheck ? String(localized: "circuit.summary.mccbTime") : nil
    }

    /// Sağlanmayan koşullar önce, sonra diğerleri (ekrandaki sıra).
    static func makeConditions(form: CircuitVerificationViewModel.Form, result: CircuitVerificationResult) -> [Condition] {
        let all = orderedChecks(form: form, result: result)
        return all.filter { $0.verdict == .notSatisfied } + all.filter { $0.verdict != .notSatisfied }
    }

    // MARK: - Koşul metinleri

    private static func orderedChecks(form: CircuitVerificationViewModel.Form,
                                      result: CircuitVerificationResult) -> [Condition] {
        let overloadFactor = 1.45.formatted2
        // Karar veren karşılaştırmalar ekranda kararla çelişmesin: tüm satır aynı, sırayı koruyan ondalıkla (ELC-117)
        let inValue = number(form.rating) ?? 0
        let ib = result.loadCurrent, iz = result.ampacity, i2 = result.conventionalTripCurrent, limitIz = 1.45 * result.ampacity
        let overloadDigits = [(ib, inValue), (inValue, iz), (ib, iz), (i2, limitIz)]
            .map { Double.fractionDigits(preserving: $0.0, $0.1, from: 2) }.max() ?? 2
        func amps(_ value: Double) -> String { value.formatted(maxFractionDigits: overloadDigits) }
        let rating = inValue.decimalString(maxFractionDigits: Double.inputDigits(overloadDigits))
        let overload = """
        IEC 60364-4-43 §433.1
        Ib ≤ In ≤ Iz · I₂ ≤ \(overloadFactor) × Iz
        Ib \(amps(ib)) A · In \(rating) A · Iz \(amps(iz)) A
        I₂ \(amps(i2)) A · \(overloadFactor) × Iz \(amps(limitIz)) A
        """
        let dropTexts = Double.formattedPercentPair(result.voltageDropPercent, limit: number(form.dropLimit) ?? 0)
        let drop = "IEC 60364-5-52 · " + String(localized: "circuit.annexG") + "\n"
            + String(format: String(localized: "cable.result.voltageDrop"), dropTexts.0, dropTexts.1)
        let estimateMark = result.fault.minimumBasis == .estimated ? "≈" : "="
        let tripTexts = Double.formattedPair(result.fault.ik1Min, result.instantaneousTripCurrent ?? result.fault.ik1Min,
                                             maxFractionDigits: 2)
        var trip = "IEC 60364-4-41 §411.4.4\nIk1 min \(estimateMark) \(tripTexts.0) A"
        if let threshold = result.instantaneousTripCurrent {
            trip += " · Ia \(tripTexts.1) A\nIa ≤ Ik1 min"
            if form.device == .mcbD, let rating = number(form.rating) {
                trip += " · Ia = \((threshold / rating).formatted2) × In"
            }
        } else if form.device == .mcbD, result.instantaneous != .unverifiable(.outsideMcbScope),
                  let rating = number(form.rating) {
            trip += "\n" + BreakerSelectionEngine.dTripBandText(rating: rating)
        }
        let tripNote: String?
        if result.instantaneous == .notSatisfied {
            tripNote = String(localized: "sc.note.belowInstantaneous")
        } else if form.device == .mccb, result.instantaneous == .satisfied {
            tripNote = String(localized: "sc.note.mccbTime")
        } else {
            tripNote = nil
        }
        let thermalResult = result.thermal
        let letThrough = number(form.letThrough)
        func withstandDigits(_ withstand: Double) -> Int {
            letThrough.map { Double.fractionDigits(preserving: withstand, $0, from: 0) } ?? 0
        }
        var thermal = "IEC 60364-4-43 §434.5.2\nk²S² ≥ I²t\n" + String(
            format: String(localized: "sc.check.thermal.detail"),
            thermalResult.withstandPhase.formatted(maxFractionDigits: withstandDigits(thermalResult.withstandPhase)),
            thermalResult.kPhase.formatted2,
            thermalResult.withstandPE.formatted(maxFractionDigits: withstandDigits(thermalResult.withstandPE)),
            thermalResult.kPE.formatted2
        )
        if let i2t = letThrough {
            let digits = Double.inputDigits(max(withstandDigits(thermalResult.withstandPhase),
                                                withstandDigits(thermalResult.withstandPE)))
            thermal += "\nI²t \(i2t.decimalString(maxFractionDigits: digits)) A²s"
        }
        return [
            Condition(title: String(localized: "circuit.check.overload"), verdict: result.overload,
                      satisfiedKey: "sc.verdict.satisfiedModel", detail: overload, note: nil),
            Condition(title: String(localized: "result.voltageDrop"), verdict: result.voltageDrop,
                      satisfiedKey: "sc.verdict.satisfiedModel", detail: drop, note: nil),
            Condition(title: String(localized: "sc.check.disconnection"), verdict: result.instantaneous,
                      satisfiedKey: "sc.verdict.satisfiedModel", detail: trip, note: tripNote),
            Condition(title: String(localized: "sc.check.thermal"), verdict: thermalResult.verdict,
                      satisfiedKey: "sc.verdict.satisfiedData", detail: thermal, note: nil),
            Condition(title: String(localized: "sc.check.breaking"), verdict: result.breakingCapacity,
                      satisfiedKey: "sc.verdict.satisfiedData", detail: breakingDetail(form: form, result: result),
                      note: nil)
        ]
    }

    /// Kesme kapasitesi satırı (kA): kapasite ile doğrulanmış değer (iki girdi) ortak ondalıkla,
    /// tahmin ile kapasite sırası korunarak; girdiler en az 4 ondalık (ELC-117/132).
    static func breakingTexts(capacity: Double, verified: Double?, estimate: Double)
        -> (capacity: String, verified: String?, estimate: String) {
        let estimateDigits = Double.fractionDigits(preserving: estimate, capacity, from: Double.kADigits(estimate))
        let pairDigits = verified.map { Double.fractionDigits(preserving: capacity, $0, from: 4) } ?? 4
        let inputDigits = Double.inputDigits(max(estimateDigits, pairDigits))
        return (capacity.decimalString(maxFractionDigits: inputDigits),
                verified?.decimalString(maxFractionDigits: inputDigits),
                estimate.formatted(maxFractionDigits: estimateDigits))
    }

    private static func breakingDetail(form: CircuitVerificationViewModel.Form,
                                       result: CircuitVerificationResult) -> String {
        let estimateKA = result.originIk3Max / 1000
        var estimate = estimateKA.formattedKA
        let comparison: String
        if let capacity = number(form.breakingCapacity) {
            // Doğrulanmış değer yokken karar tahmin ile kapasite arasında: sıra ekranda korunur (ELC-117)
            let texts = breakingTexts(capacity: capacity, verified: number(form.verifiedMaximum), estimate: estimateKA)
            estimate = texts.estimate
            if let verified = texts.verified {
                comparison = String(format: String(localized: "sc.check.breaking.detailVerified"),
                                    texts.capacity, verified, estimate)
            } else {
                comparison = String(format: String(localized: "sc.check.breaking.detail"), texts.capacity, estimate)
            }
        } else {
            comparison = String(format: String(localized: "circuit.breaking.estimate"), estimate)
        }
        let cableEnd = String(format: String(localized: "circuit.breaking.cableEnd"),
                              (result.fault.ik3Max / 1000).formattedKA)
        return "IEC 60364-4-43 §434.5.1\n" + comparison + "\n" + cableEnd
    }

    // MARK: - Girdiler

    private static func makeInputs(form: CircuitVerificationViewModel.Form) -> [InputGroup] {
        var load = [Row(label: String(localized: "phase.title"), value: form.phase.title)]
        if form.inputMode == .current {
            load.append(Row(label: String(localized: "field.current"), value: value(form.current, "A")))
        } else {
            load.append(Row(label: String(localized: form.powerUnit.isActivePower ? "power.active" : "power.apparent"),
                            value: value(form.power, form.powerUnit.title)))
        }
        load.append(Row(label: "cosφ", value: value(form.powerFactor, "")))
        load.append(Row(label: String(localized: "field.maxDrop"), value: value(form.dropLimit, "%")))

        let cable = [
            Row(label: String(localized: "material.title"), value: form.material.title),
            Row(label: String(localized: "field.insulation"), value: form.insulation.title),
            Row(label: String(localized: "field.installMethod"), value: form.method.title),
            Row(label: String(localized: "field.ambientTemp"), value: value(form.ambientTemp, "°C")),
            Row(label: String(localized: "field.circuitCount"), value: value(form.circuitCount, "")),
            Row(label: String(localized: "sc.phaseSection"), value: value(form.phaseSection, "mm²")),
            Row(label: String(localized: "sc.peSection"),
                value: isBlank(form.peSection) ? String(localized: "sc.peSection.placeholder") : value(form.peSection, "mm²")),
            Row(label: String(localized: "field.cableLength"), value: value(form.length, "m")),
            Row(label: String(localized: "field.cableReactance"), value: value(form.reactance, "Ω/km"))
        ]

        var protection = [
            Row(label: String(localized: "sc.device"), value: form.device.title),
            Row(label: String(localized: "sc.rating"), value: value(form.rating, "A"))
        ]
        if form.device == .mccb {
            protection.append(Row(label: String(localized: "sc.instantaneousSetting"),
                                  value: value(form.instantaneousSetting, "A")))
        }
        if form.device == .mcbD {
            protection.append(Row(label: String(localized: "sc.dUpperMultiple"), value: value(form.dUpperMultiple, "× In")))
        }
        protection.append(Row(label: String(localized: form.device == .fuseGG ? "sc.breakingCapacity.fuse" : "sc.breakingCapacity"),
                              value: value(form.breakingCapacity, "kA")))
        protection.append(Row(label: String(localized: "sc.letThrough"), value: value(form.letThrough, "A²s")))

        let source = [
            Row(label: String(localized: "circuit.lineVoltage"), value: value(form.voltage, "V")),
            Row(label: String(localized: "field.transformerPower"), value: value(form.transformerKVA, "kVA")),
            Row(label: String(localized: "field.ukPercent"), value: value(form.ukPercent, "%")),
            Row(label: String(localized: "sc.loadLoss"), value: value(form.loadLoss, "kW")),
            Row(label: String(localized: "sc.networkMax"), value: value(form.networkMax, "MVA")),
            Row(label: String(localized: "sc.networkMin"), value: value(form.networkMin, "MVA")),
            Row(label: String(localized: "sc.tolerance"), value: form.tolerance.title),
            Row(label: String(localized: "sc.verifiedMaximum"), value: value(form.verifiedMaximum, "kA"))
        ]

        return [
            InputGroup(title: String(localized: "circuit.load"), rows: load),
            InputGroup(title: String(localized: "shortCircuit.cableSection"), rows: cable),
            InputGroup(title: String(localized: "sc.protection.section"), rows: protection),
            InputGroup(title: String(localized: "circuit.source"), rows: source)
        ]
    }

    private static func value(_ text: String, _ unit: String) -> String {
        guard let number = Double(localizedInput: text) else { return String(localized: "report.notEntered") }
        return unit.isEmpty ? number.formatted2 : "\(number.formatted2) \(unit)"
    }

    private static func number(_ text: String) -> Double? {
        guard let value = Double(localizedInput: text), value > 0 else { return nil }
        return value
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Dosya adı

    /// "Proje/1:A" → "ElecCalc-Proje-1-A-2026-12-06.pdf"; boş proje → "ElecCalc-2026-12-06.pdf".
    static func fileName(project: String, date: Date) -> String {
        let allowed = CharacterSet.alphanumerics
        var cleaned = ""
        for scalar in project.unicodeScalars {
            cleaned += allowed.contains(scalar) ? String(scalar) : "-"
        }
        let parts = cleaned.split(separator: "-", omittingEmptySubsequences: true)
        let slug = parts.joined(separator: "-").prefix(60)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        let day = formatter.string(from: date)
        return (slug.isEmpty ? "ElecCalc-\(day)" : "ElecCalc-\(slug)-\(day)") + ".pdf"
    }
}

extension ProtectionVerdict {
    func label(satisfiedKey: String.LocalizationValue) -> String {
        switch self {
        case .satisfied:    return String(localized: satisfiedKey)
        case .notSatisfied: return String(localized: "sc.verdict.notSatisfied")
        case .unverifiable: return String(localized: "sc.verdict.unverifiable")
        }
    }

    var reasonText: String? {
        guard case .unverifiable(let reason) = self else { return nil }
        switch reason {
        case .estimatedMinimum:            return String(localized: "sc.reason.estimatedMinimum")
        case .missingInstantaneousSetting: return String(localized: "sc.reason.missingSetting")
        case .needsFuseCurve:              return String(localized: "sc.reason.fuseCurve")
        case .needsLetThrough:             return String(localized: "sc.reason.letThrough")
        case .missingBreakingCapacity:     return String(localized: "circuit.reason.missingCapacity")
        case .needsVerifiedMaximum:        return String(localized: "sc.reason.verifiedMaximum")
        case .estimateExceedsCapacity:     return String(localized: "sc.reason.estimateExceeds")
        case .outsideMcbScope:             return String(localized: "sc.reason.outsideMcbScope")
        case .needsDUpperLimit:            return String(localized: "sc.reason.dUpperLimit")
        }
    }
}

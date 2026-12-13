import XCTest
import PDFKit
@testable import ElecCalc

final class CircuitVerificationReportTests: XCTestCase {
    typealias Report = CircuitVerificationReport

    /// F3 vaka A formu (22 kW, Cu PVC B1, 10 mm², 60 m, C40, 630 kVA).
    private func caseAForm() -> CircuitVerificationViewModel.Form {
        var form = CircuitVerificationViewModel.Form()
        form.inputMode = .power
        form.power = "22"
        form.insulation = .pvc
        form.method = .conduit
        form.phaseSection = "10"
        form.length = "60"
        form.rating = "40"
        form.transformerKVA = "630"
        form.loadLoss = "6,5"
        form.networkMax = "500"
        form.networkMin = "250"
        return form
    }

    private func caseBForm() -> CircuitVerificationViewModel.Form {
        var form = caseAForm()
        form.power = "9"
        form.phaseSection = "2,5"
        form.length = "250"
        form.rating = "16"
        return form
    }

    private func result(for form: CircuitVerificationViewModel.Form) throws -> CircuitVerificationResult {
        let model = CircuitVerificationViewModel()
        model.form = form
        model.calculate()
        return try XCTUnwrap(model.result)
    }

    private let date = Date(timeIntervalSince1970: 1_796_558_400) // 2026-12-06 12:00 UTC

    private func metadata(project: String = "Test", company: String = "") -> Report.Metadata {
        .init(project: project, company: company, preparedBy: "", date: date, appVersion: "1.5 (16)")
    }

    private func text(of data: Data) throws -> (String, Int) {
        let document = try XCTUnwrap(PDFDocument(data: data))
        return (normalized(document.string ?? ""), document.pageCount)
    }

    /// PDF metin çıkarımı dar/bölünmez boşlukları düz boşluğa çevirebilir (fr "1,77 %")
    private func normalized(_ string: String) -> String {
        string.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @MainActor
    func testR1CaseAPDFContainsSummaryValuesAndClauses() throws {
        let form = caseAForm()
        let result = try result(for: form)
        let report = Report(form: form, result: result, metadata: metadata())
        let data = PDFReportRenderer.render(report)
        let (string, pages) = try text(of: data)
        XCTAssertGreaterThanOrEqual(pages, 1)
        // Şartname sırası: Özet → Girdiler → Koşullar
        let order = [String(localized: "report.summary"), String(localized: "report.inputs"),
                     String(localized: "report.conditions"), String(localized: "report.assumptions")]
            .map { string.range(of: $0)?.lowerBound }
        XCTAssertFalse(order.contains { $0 == nil })
        XCTAssertEqual(order.compactMap { $0 }, order.compactMap { $0 }.sorted())
        for expected in [result.status.title, result.loadCurrent.formatted(maxFractionDigits: 2), result.voltageDropPercent.formattedPercent(maxFractionDigits: 2),
                         result.fault.ik1Min.formatted(maxFractionDigits: 2), "IEC 60364-4-43", "IEC 60364-4-41", "Test"] {
            XCTAssertTrue(string.contains(normalized(expected)), "PDF metninde yok: \(expected)")
        }
        XCTAssertEqual(result.status, .partiallyVerified)
        XCTAssertFalse(string.contains(String(localized: "report.company")), "Firma boşken satır yazılmamalı")
    }

    @MainActor
    func testR1CompanyRowAppearsWhenSet() throws {
        let form = caseAForm()
        let report = Report(form: form, result: try result(for: form), metadata: metadata(company: "Volt SPRL"))
        let (string, _) = try text(of: PDFReportRenderer.render(report))
        XCTAssertTrue(string.contains("Volt SPRL"))
    }

    /// zh-Hans/ko (1.4.1): CJK proje ve firma adları PDF'e glif olarak gömülür ve geri okunabilir.
    @MainActor
    func testCJKProjectAndCompanyNamesRenderAsText() throws {
        let form = caseAForm()
        let project = "上海配电改造项目 2026"
        let company = "서울전기 주식회사"
        let report = Report(form: form, result: try result(for: form),
                            metadata: metadata(project: project, company: company))
        let (string, pages) = try text(of: PDFReportRenderer.render(report))
        XCTAssertGreaterThanOrEqual(pages, 1)
        XCTAssertTrue(string.contains("上海配电改造项目"), "Çince proje adı PDF metninde yok")
        XCTAssertTrue(string.contains("서울전기"), "Korece firma adı PDF metninde yok")
    }

    @MainActor
    func testR2CaseBFailingConditionsComeFirst() throws {
        let form = caseBForm()
        let result = try result(for: form)
        XCTAssertEqual(result.status, .notSatisfied)
        let report = Report(form: form, result: result, metadata: metadata())
        XCTAssertEqual(report.conditions.prefix(2).map(\.verdict), [.notSatisfied, .notSatisfied])
        XCTAssertEqual(report.conditions.prefix(2).map(\.title),
                       [String(localized: "result.voltageDrop"), String(localized: "sc.check.disconnection")])
        let (string, _) = try text(of: PDFReportRenderer.render(report))
        XCTAssertTrue(string.contains(result.status.title))
    }

    @MainActor
    func testR3ReportConditionsAreTheScreenSource() throws {
        let form = caseAForm()
        let result = try result(for: form)
        let report = Report(form: form, result: result, metadata: metadata())
        let screen = Report.makeConditions(form: form, result: result)
        XCTAssertEqual(report.conditions.map(\.detail), screen.map(\.detail))
        XCTAssertEqual(report.conditions.map(\.verdict),
                       [result.overload, result.voltageDrop, result.instantaneous, result.thermal.verdict,
                        result.breakingCapacity])
        XCTAssertTrue(report.conditions[0].detail.contains("Iz \(result.ampacity.formatted2) A"))
        XCTAssertEqual(report.conditions[4].guidance, String(localized: "circuit.reason.missingCapacity"))
        // Girdiler: boş isteğe bağlı alan "girilmedi" yazar
        let protection = try XCTUnwrap(report.inputs.first { $0.title == String(localized: "sc.protection.section") })
        XCTAssertTrue(protection.rows.contains { $0.value == String(localized: "report.notEntered") })
    }

    @MainActor
    func testR5LongTextPaginatesWithFooter() throws {
        let form = caseAForm()
        let long = Array(repeating: String(localized: "assumption.circuitVerification"), count: 12).joined(separator: "\n")
        let report = Report(form: form, result: try result(for: form), metadata: metadata(), assumptions: long)
        let (string, pages) = try text(of: PDFReportRenderer.render(report))
        XCTAssertGreaterThanOrEqual(pages, 2)
        XCTAssertTrue(string.contains(String(format: String(localized: "report.page"), "\(pages)", "\(pages)")))
    }

    func testPaperSizeFollowsRegion() {
        XCTAssertEqual(PDFReportRenderer.paperSize(region: Locale.Region("US")), PDFReportRenderer.letter)
        XCTAssertEqual(PDFReportRenderer.paperSize(region: Locale.Region("CA")), PDFReportRenderer.letter)
        XCTAssertEqual(PDFReportRenderer.paperSize(region: Locale.Region("BE")), PDFReportRenderer.a4)
        XCTAssertEqual(PDFReportRenderer.paperSize(region: nil), PDFReportRenderer.a4)
    }

    func testR7FileNameIsSanitized() {
        XCTAssertEqual(Report.fileName(project: "Proje/1:A", date: date), "ElecCalc-Proje-1-A-2026-12-06.pdf")
        XCTAssertEqual(Report.fileName(project: "  ", date: date), "ElecCalc-2026-12-06.pdf")
        XCTAssertEqual(Report.fileName(project: "Şantiye B blok", date: date), "ElecCalc-Şantiye-B-blok-2026-12-06.pdf")
    }

    @MainActor
    func testR6InputChangeClearsResultSoNoStaleReport() throws {
        let model = CircuitVerificationViewModel()
        model.form = caseAForm()
        model.calculate()
        XCTAssertNotNil(model.result)
        model.form.length = "61"
        XCTAssertNil(model.result)
    }

    // MARK: - ELC-117: yuvarlama kararla çelişmemeli

    private func localized(_ text: String) -> String {
        text.replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".")
    }

    func testPairKeepsOrderNearThreshold() {
        // Ia 400 A, Ik1 min 399 A: iki değer "0,4 kA" görünmemeli
        let pair = Double.formattedKAPair(0.399, 0.4)
        XCTAssertEqual(pair.0, localized("0.399"))
        XCTAssertEqual(pair.1, localized("0.4"))
        XCTAssertNotEqual(pair.0, pair.1)
    }

    func testPositiveValueNeverShowsZero() {
        XCTAssertEqual(0.003.formattedKA, localized("0.003"))
        XCTAssertEqual(0.0004.formatted(maxFractionDigits: 2), localized("0.0004"))
        XCTAssertEqual(0.0.formattedKA, "0")
    }

    func testPercentPairKeepsDropAboveLimit() {
        let pair = Double.formattedPercentPair(4.004, limit: 4)
        XCTAssertNotEqual(pair.0, pair.1)
        XCTAssertTrue(pair.0.contains(localized("4.004")), pair.0)
    }

    func testPairKeepsBaseDigitsWhenOrderIsClear() {
        XCTAssertEqual(Double.resultDigits([.resultAndInput(37.358, 40)], from: 2), 2)
        XCTAssertEqual(Double.resultDigits([.results(40, 40)], from: 2), 2)
        XCTAssertEqual(Double.formattedKAPair(23.69, 25).0, localized("23.7"))
        XCTAssertEqual(Double.formattedKAPair(24.96, 25).0, localized("24.96"))
    }

    func testReportOverloadLineKeepsOrderAgainstRating() {
        // Ib 40,004 A ile In 40 A: Ib "40" basılmamalı
        XCTAssertEqual(Double.resultDigits([.resultAndInput(40.004, 40)], from: 2), 3)
    }

    // MARK: - ELC-123: karar gerçek biçimlenmiş metinden

    func testPairUsesFormatterRounding() {
        let ka = Double.formattedKAPair(1.255, 1.26)
        XCTAssertNotEqual(ka.0, ka.1, "\(ka)")
        let percent = Double.formattedPercentPair(0.545, limit: 0.54)
        XCTAssertNotEqual(percent.0, percent.1, "\(percent)")
    }

    func testTinyAndVeryCloseValuesStayDistinct() {
        XCTAssertNotEqual(0.0000004.formattedKA, "0")
        XCTAssertNotEqual(0.0000004.formattedKA, 0.0.formattedKA)
        let close = Double.formattedKAPair(0.3999999, 0.4)
        XCTAssertNotEqual(close.0, close.1, "\(close)")
    }

    // MARK: - ELC-124: paylaşım metni kısa gösterimden bağımsız

    func testShareTextKeepsHistoryPrecision() {
        let value = 3.4872
        let shown = value.formattedKA
        XCTAssertEqual(shown, localized("3.49"))
        let card = ResultCardView(title: "Ik1 min", value: shown, unit: "kA", formula: "f",
                                  exportValue: ShortCircuitView.exportKA(value, shown: shown))
        XCTAssertTrue(card.exportText.contains(value.formatted2), card.exportText)
        XCTAssertTrue(card.exportText.contains(localized("3.4872")), card.exportText)
        // Kart daha uzun gösteriyorsa (çift kuralı) paylaşım onu kısaltmaz
        XCTAssertEqual(ShortCircuitView.exportKA(0.3999999, shown: localized("0.3999999")), localized("0.3999999"))
    }

    // MARK: - ELC-132: girdiler de seçilen hassasiyetle

    func testReportOverloadLineShowsRatingDistinctFromIb() throws {
        // Codex vakası: Ib = 40 A, In = 39,99999 A → Ib > In, ikisi de "40" basılmamalı
        var form = caseAForm()
        form.inputMode = .current
        form.current = "40"
        form.rating = "39,99999"
        let model = CircuitVerificationViewModel()
        model.form = form
        model.calculate()
        let result = try XCTUnwrap(model.result)
        let report = Report(form: form, result: result,
                            metadata: .init(project: "", company: "", preparedBy: "", date: .now, appVersion: "1"))
        let overload = try XCTUnwrap(report.conditions.first { $0.title == String(localized: "circuit.check.overload") }).detail
        XCTAssertTrue(overload.contains("In \(localized("39.99999")) A"), overload)
        XCTAssertTrue(overload.contains("Ib 40 A"), overload)
    }

    func testBreakingTextsKeepCapacityAndVerifiedApart() {
        let texts = CircuitVerificationReport.breakingTexts(capacity: 25, verified: 25.00001, estimate: 23.69)
        XCTAssertEqual(texts.capacity, "25")
        XCTAssertEqual(texts.verified, localized("25.00001"))
        XCTAssertEqual(texts.estimate, localized("23.7"))
        let unverified = CircuitVerificationReport.breakingTexts(capacity: 10, verified: nil, estimate: 10.00004)
        XCTAssertNotEqual(unverified.capacity, unverified.estimate)
    }

    func testPercentLimitKeepsInputPrecision() {
        let pair = Double.formattedPercentPair(1.7734, limit: 3.125)
        XCTAssertTrue(pair.0.contains(localized("1.77")), pair.0)
        XCTAssertTrue(pair.1.contains(localized("3.125")), pair.1)
    }

    // MARK: - ELC-138: girdi özeti tam, eşit çiftler eşit

    private func report(_ form: CircuitVerificationViewModel.Form) throws -> Report {
        let model = CircuitVerificationViewModel()
        model.form = form
        model.calculate()
        let result = try XCTUnwrap(model.result)
        return Report(form: form, result: result,
                      metadata: .init(project: "", company: "", preparedBy: "", date: .now, appVersion: "1"))
    }

    private func detail(_ report: Report, _ key: String.LocalizationValue) throws -> String {
        try XCTUnwrap(report.conditions.first { $0.title == String(localized: key) }).detail
    }

    func testInputSummaryMatchesConditionPrecision() throws {
        var form = caseAForm()
        form.inputMode = .current
        form.current = "40"
        form.rating = "39,99999"
        form.breakingCapacity = "25,00001"
        form.verifiedMaximum = "25"
        let report = try report(form)
        let rows = report.inputs.flatMap(\.rows).map(\.value)
        XCTAssertTrue(rows.contains("\(localized("39.99999")) A"), "\(rows)")
        XCTAssertTrue(rows.contains("\(localized("25.00001")) kA"), "\(rows)")
        XCTAssertTrue(try detail(report, "circuit.check.overload").contains("In \(localized("39.99999")) A"))
        XCTAssertTrue(try detail(report, "sc.check.breaking").contains(localized("25.00001")))
    }

    func testEqualPairsPrintEqual() throws {
        let percent = Double.formattedPercentPair(3.125, limit: 3.125)
        XCTAssertEqual(percent.0, percent.1)
        let breaking = CircuitVerificationReport.breakingTexts(capacity: 24.96, verified: nil, estimate: 24.96)
        XCTAssertEqual(breaking.capacity, breaking.estimate)

        var form = caseAForm()
        form.inputMode = .current
        form.current = "40"
        form.rating = "40"
        form.letThrough = "1322500"
        let report = try report(form)
        XCTAssertTrue(try detail(report, "circuit.check.overload").contains("Ib 40 A · In 40 A"))
        let thermal = try detail(report, "sc.check.thermal")
        XCTAssertTrue(thermal.contains("1\(Locale.current.groupingSeparator ?? ",")322\(Locale.current.groupingSeparator ?? ",")500 A²s (k"), thermal)
        XCTAssertTrue(thermal.contains("I²t 1\(Locale.current.groupingSeparator ?? ",")322\(Locale.current.groupingSeparator ?? ",")500 A²s"), thermal)
    }

    func testPercentLimitWithoutBinaryNoise() {
        let pair = Double.formattedPercentPair(1.7734, limit: 4.1)
        XCTAssertTrue(pair.1.contains(localized("4.1")), pair.1)
        XCTAssertFalse(pair.1.contains("0000"), pair.1)
    }
}

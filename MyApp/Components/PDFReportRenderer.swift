import UIKit
import CoreText

/// F4: Devre doğrulama raporunu seçilebilir metinli, çok sayfalı PDF'e çizer (bağımlılık yok).
enum PDFReportRenderer {
    static let a4 = CGSize(width: 595.28, height: 841.89)
    static let letter = CGSize(width: 612, height: 792)

    /// ABD ve Kanada Letter, diğer bölgeler A4.
    static func paperSize(region: Locale.Region? = Locale.current.region) -> CGSize {
        switch region?.identifier {
        case "US", "CA": return letter
        default:         return a4
        }
    }

    private static let margin: CGFloat = 48
    private static let footerHeight: CGFloat = 24

    static func render(_ report: CircuitVerificationReport, pageSize: CGSize = paperSize()) -> Data {
        let text = attributedText(for: report, width: pageSize.width - 2 * margin)
        let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
        let textRect = CGRect(x: margin, y: margin + footerHeight,
                              width: pageSize.width - 2 * margin,
                              height: pageSize.height - 2 * margin - footerHeight)
        let path = CGPath(rect: textRect, transform: nil)

        var ranges: [CFRange] = []
        var location = 0
        while location < text.length {
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            ranges.append(visible)
            location += visible.length
        }
        if ranges.isEmpty { ranges = [CFRange(location: 0, length: 0)] }

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: report.title,
            kCGPDFContextCreator as String: "ElecCalc \(report.metadata.appVersion)"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize), format: format)
        return renderer.pdfData { context in
            for (index, range) in ranges.enumerated() {
                context.beginPage()
                let cg = context.cgContext
                cg.saveGState()
                cg.textMatrix = .identity
                cg.translateBy(x: 0, y: pageSize.height)
                cg.scaleBy(x: 1, y: -1)
                let frame = CTFramesetterCreateFrame(framesetter, range, path, nil)
                CTFrameDraw(frame, cg)
                cg.restoreGState()
                drawFooter(report: report, page: index + 1, of: ranges.count, pageSize: pageSize)
            }
        }
    }

    private static func drawFooter(report: CircuitVerificationReport, page: Int, of total: Int, pageSize: CGSize) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8),
            .foregroundColor: UIColor.darkGray
        ]
        let left = "ElecCalc · " + report.metadata.date.formatted(date: .abbreviated, time: .shortened)
        let right = String(format: String(localized: "report.page"), "\(page)", "\(total)")
        let y = pageSize.height - margin + 6
        (left as NSString).draw(at: CGPoint(x: margin, y: y), withAttributes: attributes)
        let size = (right as NSString).size(withAttributes: attributes)
        (right as NSString).draw(at: CGPoint(x: pageSize.width - margin - size.width, y: y), withAttributes: attributes)
    }

    // MARK: - Metin

    private static func attributedText(for report: CircuitVerificationReport, width: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        func add(_ string: String, font: UIFont, color: UIColor = .black, spacingBefore: CGFloat = 0,
                 tabbed: Bool = false) {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacingBefore = spacingBefore
            style.paragraphSpacing = 2
            style.lineBreakMode = .byWordWrapping
            if tabbed {
                let column = width * 0.45
                style.tabStops = [NSTextTab(textAlignment: .left, location: column)]
                style.headIndent = column
            }
            out.append(NSAttributedString(string: string + "\n", attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: style
            ]))
        }
        let title = UIFont.systemFont(ofSize: 18, weight: .bold)
        let heading = UIFont.systemFont(ofSize: 13, weight: .bold)
        let subheading = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        let body = UIFont.systemFont(ofSize: 9.5)
        let small = UIFont.systemFont(ofSize: 8.5)

        add(report.title, font: title)
        let meta = report.metadata
        var metaRows: [(String, String)] = []
        let project = meta.project.trimmingCharacters(in: .whitespacesAndNewlines)
        if !project.isEmpty { metaRows.append((String(localized: "report.project"), project)) }
        let company = meta.company.trimmingCharacters(in: .whitespacesAndNewlines)
        if !company.isEmpty { metaRows.append((String(localized: "report.company"), company)) }
        let preparedBy = meta.preparedBy.trimmingCharacters(in: .whitespacesAndNewlines)
        if !preparedBy.isEmpty { metaRows.append((String(localized: "report.preparedBy"), preparedBy)) }
        metaRows.append((String(localized: "report.date"), meta.date.formatted(date: .long, time: .shortened)))
        metaRows.append((String(localized: "report.appVersion"), meta.appVersion))
        for (index, row) in metaRows.enumerated() {
            add("\(row.0)\t\(row.1)", font: body, spacingBefore: index == 0 ? 6 : 0, tabbed: true)
        }

        add(String(localized: "report.summary"), font: heading, spacingBefore: 14)
        add(mark(for: report.status) + " " + report.status.title, font: UIFont.systemFont(ofSize: 14, weight: .bold),
            color: color(for: report.status), spacingBefore: 4)
        if let note = report.summaryNote { add(note, font: body, spacingBefore: 2) }
        for condition in report.conditions where condition.verdict != .satisfied {
            var line = mark(for: condition.verdict) + " " + condition.title + ": " + condition.verdictText
            if let guidance = condition.verdict.reasonText { line += " — " + guidance }
            add(line, font: body, color: color(for: condition.verdict), spacingBefore: 2)
        }

        add(String(localized: "report.inputs"), font: heading, spacingBefore: 14)
        for group in report.inputs {
            add(group.title, font: subheading, spacingBefore: 8)
            for row in group.rows { add("\(row.label)\t\(row.value)", font: body, tabbed: true) }
        }

        add(String(localized: "report.conditions"), font: heading, spacingBefore: 14)
        for condition in report.conditions {
            add(condition.title, font: subheading, spacingBefore: 8)
            add(mark(for: condition.verdict) + " " + condition.verdictText, font: subheading,
                color: color(for: condition.verdict))
            add(condition.detail, font: body)
            if let guidance = condition.guidance { add(guidance, font: body, spacingBefore: 2) }
        }

        add(String(localized: "report.assumptions"), font: heading, spacingBefore: 14)
        add(report.assumptions, font: small, spacingBefore: 4)
        add(String(localized: "report.disclaimer"), font: small, spacingBefore: 4)
        return out
    }

    private static func mark(for verdict: ProtectionVerdict) -> String {
        switch verdict {
        case .satisfied:    return "✓"
        case .notSatisfied: return "✗"
        case .unverifiable: return "?"
        }
    }

    private static func mark(for status: CircuitVerificationResult.Status) -> String {
        switch status {
        case .satisfied:         return "✓"
        case .notSatisfied:      return "✗"
        case .partiallyVerified: return "?"
        }
    }

    private static func color(for verdict: ProtectionVerdict) -> UIColor {
        switch verdict {
        case .satisfied:    return UIColor(red: 0.10, green: 0.50, blue: 0.20, alpha: 1)
        case .notSatisfied: return UIColor(red: 0.75, green: 0.10, blue: 0.10, alpha: 1)
        case .unverifiable: return UIColor(red: 0.70, green: 0.42, blue: 0.00, alpha: 1)
        }
    }

    private static func color(for status: CircuitVerificationResult.Status) -> UIColor {
        switch status {
        case .satisfied:         return color(for: ProtectionVerdict.satisfied)
        case .notSatisfied:      return color(for: ProtectionVerdict.notSatisfied)
        case .partiallyVerified: return color(for: ProtectionVerdict.unverifiable(.estimatedMinimum))
        }
    }
}

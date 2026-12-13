import SwiftUI
import SwiftData

struct ShortCircuitView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = ShortCircuitViewModel()

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: AppTheme.Spacing.extraLarge) {
                // Kaynak: şebeke + trafo
                VStack(spacing: AppTheme.Spacing.large) {
                    InputFieldView(
                        label: String(localized: "circuit.lineVoltage"),
                        text: $viewModel.systemVoltageText,
                        unit: "V",
                        isValueAllowed: viewModel.isVoltageValid
                    )
                    UnitPickerView(
                        title: String(localized: "sc.tolerance"),
                        selection: $viewModel.tolerance,
                        labelProvider: { $0.title }
                    )
                    InputFieldView(
                        label: String(localized: "field.transformerPower"),
                        text: $viewModel.transformerPowerText,
                        unit: "kVA"
                    )
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: String(localized: "field.ukPercent"),
                            text: $viewModel.ukPercentText,
                            unit: "%"
                        )
                        InputFieldView(
                            label: String(localized: "sc.loadLoss"),
                            text: $viewModel.loadLossText,
                            unit: "kW",
                            placeholder: String(localized: "field.optional"),
                            isValueAllowed: viewModel.isLoadLossValid
                        )
                    }
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: String(localized: "sc.networkMax"),
                            text: $viewModel.networkMaxText,
                            unit: "MVA",
                            placeholder: String(localized: "field.optional"),
                            isValueAllowed: viewModel.isNetworkMaxValid
                        )
                        InputFieldView(
                            label: String(localized: "sc.networkMin"),
                            text: $viewModel.networkMinText,
                            unit: "MVA",
                            placeholder: String(localized: "field.optional"),
                            isValueAllowed: viewModel.isNetworkMinValid
                        )
                    }
                }

                // Kablo (isteğe bağlı)
                VStack(spacing: AppTheme.Spacing.large) {
                    Text(String(localized: "shortCircuit.cableSection"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    UnitPickerView(
                        title: String(localized: "material.title"),
                        selection: $viewModel.material,
                        labelProvider: { $0.title }
                    )
                    UnitPickerView(
                        title: String(localized: "field.insulation"),
                        selection: $viewModel.insulation,
                        labelProvider: { $0.title }
                    )
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: String(localized: "sc.phaseSection"),
                            text: $viewModel.phaseSectionText,
                            unit: "mm²",
                            placeholder: String(localized: "field.optional"),
                            isValueAllowed: viewModel.isPhaseSectionValid
                        )
                        InputFieldView(
                            label: String(localized: "sc.peSection"),
                            text: $viewModel.peSectionText,
                            unit: "mm²",
                            placeholder: String(localized: "sc.peSection.placeholder"),
                            isValueAllowed: viewModel.isPeSectionValid
                        )
                    }
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: String(localized: "field.cableLength"),
                            text: $viewModel.cableLengthText,
                            unit: "m",
                            placeholder: String(localized: "field.optional")
                        )
                        InputFieldView(
                            label: String(localized: "field.cableReactance"),
                            text: $viewModel.cableReactancePerKmText,
                            unit: "Ω/km"
                        )
                    }
                    if viewModel.isCableIncomplete {
                        WarningNoteView(text: String(localized: "sc.warning.cableIncomplete"))
                    }
                }

                // Koruma kontrolü (isteğe bağlı, F2)
                VStack(spacing: AppTheme.Spacing.large) {
                    Text(String(localized: "sc.protection.section"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    UnitPickerView(
                        title: String(localized: "sc.device"),
                        selection: $viewModel.deviceChoice,
                        labelProvider: { $0.title }
                    )
                    if viewModel.isProtectionActive {
                        HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                            InputFieldView(
                                label: String(localized: "sc.rating"),
                                text: $viewModel.ratingText,
                                unit: "A",
                                isValueAllowed: viewModel.isRatingValid
                            )
                            if viewModel.deviceChoice == .mccb {
                                InputFieldView(
                                    label: String(localized: "sc.instantaneousSetting"),
                                    text: $viewModel.instantaneousSettingText,
                                    unit: "A",
                                    placeholder: String(localized: "field.optional"),
                                    isValueAllowed: viewModel.isInstantaneousSettingValid
                                )
                            }
                            if viewModel.deviceChoice == .mcbD {
                                InputFieldView(
                                    label: String(localized: "sc.dUpperMultiple"),
                                    text: $viewModel.dUpperMultipleText,
                                    unit: "× In",
                                    placeholder: String(localized: "field.optional"),
                                    isValueAllowed: viewModel.isDUpperMultipleValid
                                )
                            }
                        }
                        HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                            InputFieldView(
                                label: String(localized: viewModel.deviceChoice == .fuseGG
                                              ? "sc.breakingCapacity.fuse" : "sc.breakingCapacity"),
                                text: $viewModel.breakingCapacityText,
                                unit: "kA",
                                placeholder: String(localized: "field.optional"),
                                isValueAllowed: viewModel.isBreakingCapacityValid
                            )
                            InputFieldView(
                                label: String(localized: "sc.verifiedMaximum"),
                                text: $viewModel.verifiedMaximumText,
                                unit: "kA",
                                placeholder: String(localized: "field.optional"),
                                isValueAllowed: viewModel.isVerifiedMaximumValid
                            )
                        }
                        InputFieldView(
                            label: String(localized: "sc.letThrough"),
                            text: $viewModel.letThroughText,
                            unit: "A²s",
                            placeholder: String(localized: "field.optional"),
                            isValueAllowed: viewModel.isLetThroughValid
                        )
                    }
                }

                CalculateButton(
                    title: String(localized: "action.calculate"),
                    isEnabled: viewModel.canCalculate,
                    didSucceed: { viewModel.result != nil }
                ) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                        viewModel.calculate()
                    }
                    if viewModel.result != nil {
                        viewModel.saveToHistory(modelContext: modelContext)
                    }
                }

                if viewModel.hasCalculated, let result = viewModel.result {
                    ResultCardView(
                        title: String(localized: "sc.result.ik3max"),
                        value: (result.ik3Max / 1000).formattedKA,
                        unit: "kA",
                        formula: "Ik3 = c_max × U / (√3 × |Zk|)\nc_max \(result.cMax.formatted2) · K_T \(result.transformerCorrection.formatted2) · |Zk| \((result.impedance3Max.magnitude * 1000).formatted2) mΩ",
                        exportValue: Self.exportKA(result.ik3Max / 1000, shown: (result.ik3Max / 1000).formattedKA)
                    )
                    ResultCardView(
                        title: String(localized: "sc.result.peak3"),
                        value: (result.peak / 1000).formattedKA,
                        unit: "kA",
                        formula: "ip = κ × √2 × Ik3,  κ = \(1.02.formatted2) + \(0.98.formatted2)·e^(−3R/X) = \(result.kappa.formatted2)",
                        exportValue: Self.exportKA(result.peak / 1000, shown: (result.peak / 1000).formattedKA)
                    )
                    // Nominal ρ20/S ile tahmin: doğrulanmış üst sınır değil (ELC-021)
                    WarningNoteView(text: String(localized: "sc.warning.maxEstimate"))
                    ResultCardView(
                        title: String(localized: "sc.result.ik1max"),
                        value: (result.ik1Max / 1000).formattedKA,
                        unit: "kA",
                        formula: "Ik1 = c_max × U0 / |⅔ZQ + K_T·ZT + Zf + ZPE|",
                        exportValue: Self.exportKA(result.ik1Max / 1000, shown: (result.ik1Max / 1000).formattedKA)
                    )
                    ResultCardView(
                        title: String(localized: "sc.result.ik1min"),
                        value: ik1MinTexts(result).ik1,
                        unit: "kA",
                        formula: ik1MinFormula(result),
                        exportValue: Self.exportKA(result.ik1Min / 1000, shown: ik1MinTexts(result).ik1)
                    )
                    .id("ik1min")
                    if result.minimumBasis == .estimated {
                        WarningNoteView(text: String(localized: "sc.warning.minEstimated"))
                    }

                    if let protection = viewModel.protection {
                        ProtectionVerdictCard(
                            title: String(localized: "sc.check.disconnection"),
                            verdict: protection.disconnection,
                            satisfiedKey: "sc.verdict.satisfiedModel",
                            detail: disconnectionDetail(protection, result: result),
                            note: disconnectionNote(protection)
                        )
                        if let thermal = protection.thermal {
                            ProtectionVerdictCard(
                                title: String(localized: "sc.check.thermal"),
                                verdict: thermal.verdict,
                                satisfiedKey: "sc.verdict.satisfiedData",
                                detail: "k²S² ≥ I²t\n" + String(
                                    format: String(localized: "sc.check.thermal.detail"),
                                    thermal.withstandPhase.rounded().formatted2, thermal.kPhase.formatted2,
                                    thermal.withstandPE.rounded().formatted2, thermal.kPE.formatted2
                                )
                            )
                        }
                        if let breaking = protection.breaking, let capacity = protection.breakingCapacity {
                            ProtectionVerdictCard(
                                title: String(localized: "sc.check.breaking"),
                                verdict: breaking,
                                satisfiedKey: "sc.verdict.satisfiedData",
                                detail: breakingDetail(protection, capacity: capacity)
                            )
                        }
                    }
                }

                AssumptionNoteView(text: String(localized: "assumption.shortCircuit"))
                    .id("assumption")
            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
#if DEBUG
        .task {
            // Ekran görüntüsü: sonuç kartlarına kaydır
            if ProcessInfo.processInfo.arguments.contains("scrollToResults") {
                try? await Task.sleep(for: .seconds(1))
                proxy.scrollTo("ik1min", anchor: .top)
            }
        }
#endif
        }
        .hideKeyboardOnTap()
        .navigationTitle(String(localized: "category.shortCircuit"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "action.clear"), action: viewModel.clear)
            }
        }
    }

    /// Paylaşılan kA değeri en az geçmiş kaydı (formatted2) kadar hassas; kart daha uzun gösteriyorsa o (ELC-124)
    static func exportKA(_ value: Double, shown: String) -> String {
        let history = value.formatted2
        return shown.count > history.count ? shown : history
    }

    /// Ik1 min ve Ia aynı ondalıkla, sıraları korunarak: kart ile karar satırı çelişmesin (ELC-117)
    private func ik1MinTexts(_ result: ShortCircuitResult) -> (ik1: String, ia: String?) {
        let ik1 = result.ik1Min / 1000
        guard let ia = viewModel.protection?.tripCurrent.map({ $0 / 1000 }) else { return (ik1.formattedKA, nil) }
        let pair = Double.formattedKAPair(ik1, ia)
        return (pair.0, pair.1)
    }

    private func disconnectionDetail(_ protection: ProtectionCheckResult, result: ShortCircuitResult) -> String {
        let texts = ik1MinTexts(result)
        let ik1 = "Ik1 min \(texts.ik1) kA"
        if protection.device == .mcbD, protection.tripCurrent == nil, protection.disconnection != .unverifiable(.outsideMcbScope) {
            return BreakerSelectionEngine.dTripBandText(rating: protection.rating) + "\n" + ik1
        }
        guard let ia = protection.tripCurrent else { return ik1 }
        // t < 0,1 s yalnız IEC 60898-1 MCB için (Tablo 7); MCCB'de süre üreticiden
        let rule: String
        switch protection.device {
        case .mccb: rule = "Ia = \(1.2.formatted2) × Ii ≤ Ik1 min"
        case .mcbD: rule = "Ia = \((ia / protection.rating).formatted2) × In ≤ Ik1 min (t < \(0.1.formatted2) s)"
        default:    rule = "Ia ≤ Ik1 min (t < \(0.1.formatted2) s)"
        }
        return "\(rule)\nIa \(texts.ia ?? (ia / 1000).formattedKA) kA · \(ik1)"
    }

    /// Kararın dayandığı akım kartta görünsün: doğrulanmış değer girildiyse o, yoksa yalnız tahmin (ELC-034)
    private func breakingDetail(_ protection: ProtectionCheckResult, capacity: Double) -> String {
        let estimateKA = protection.originIk3Max / 1000
        let estimate = estimateKA.formatted(maxFractionDigits: Double.fractionDigits(
            preserving: estimateKA, capacity / 1000, from: Double.kADigits(estimateKA)))
        guard let verified = protection.verifiedMaximum else {
            return String(format: String(localized: "sc.check.breaking.detail"), (capacity / 1000).formatted2, estimate)
        }
        return String(
            format: String(localized: "sc.check.breaking.detailVerified"),
            (capacity / 1000).formatted2, (verified / 1000).formatted2, estimate
        )
    }

    private func disconnectionNote(_ protection: ProtectionCheckResult) -> String? {
        switch protection.disconnection {
        case .notSatisfied:
            return String(localized: "sc.note.belowInstantaneous")
        case .satisfied where protection.device == .mccb:
            return String(localized: "sc.note.mccbTime")
        default:
            return nil
        }
    }

    private func ik1MinFormula(_ result: ShortCircuitResult) -> String {
        var lines = ["Ik1 = c_min × U0 / |Zs|,  c_min \(result.cMin.formatted2)"]
        lines.append(String(
            format: String(localized: "sc.result.loopImpedance"),
            (result.loopImpedanceMin.magnitude * 1000).formatted2
        ))
        if let thetaPhase = result.endTemperaturePhase {
            var line = String(format: String(localized: "sc.result.hotConductor"), Int(thetaPhase))
            if let thetaPE = result.endTemperaturePE, thetaPE != thetaPhase {
                line += " / PE \(Int(thetaPE)) °C"
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}

/// F2 karar kartı: uygun / sağlanmıyor / doğrulanamadı (+ neden)
struct ProtectionVerdictCard: View {
    let title: String
    let verdict: ProtectionVerdict
    let satisfiedKey: String.LocalizationValue
    let detail: String
    var note: String? = nil

    private var style: (symbol: String, color: Color, label: String) {
        let label = verdict.label(satisfiedKey: satisfiedKey)
        switch verdict {
        case .satisfied:    return ("checkmark.circle.fill", .green, label)
        case .notSatisfied: return ("xmark.octagon.fill", .red, label)
        case .unverifiable: return ("questionmark.circle.fill", AppTheme.Brand.amber, label)
        }
    }

    private var reason: String? { verdict.reasonText }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.regular) {
            Text(title)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(AppTheme.Brand.electricBlue)
            Label(style.label, systemImage: style.symbol)
                .font(.title3.weight(.heavy))
                .foregroundStyle(style.color)
            Divider()
            Text(detail)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if let text = reason ?? note {
                Text(text)
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppTheme.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
                .stroke(style.color.opacity(0.4), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

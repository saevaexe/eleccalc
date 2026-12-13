import SwiftUI
import SwiftData

struct CableSectionView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = CableSectionViewModel()

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: AppTheme.Spacing.extraLarge) {
                UnitPickerView(
                    title: String(localized: "material.title"),
                    selection: $viewModel.material,
                    labelProvider: { $0.title }
                )

                UnitPickerView(
                    title: String(localized: "phase.title"),
                    selection: $viewModel.phaseConfig,
                    labelProvider: { $0.title }
                )

                UnitPickerView(
                    title: String(localized: "cable.inputMode"),
                    selection: $viewModel.inputMode,
                    labelProvider: { $0.title }
                )

                VStack(spacing: AppTheme.Spacing.large) {
                    if viewModel.inputMode == .current {
                        InputFieldView(label: String(localized: "field.current"), text: $viewModel.currentText, unit: "A")
                    } else {
                        PowerInputFields(
                            powerText: $viewModel.powerText,
                            powerUnit: $viewModel.powerUnit,
                            powerFactorText: $viewModel.powerFactorText,
                            showsPowerFactor: false
                        )
                    }
                    InputFieldView(label: String(localized: "field.length"), text: $viewModel.lengthText, unit: "m")
                    InputFieldView(label: String(localized: "field.voltage"), text: $viewModel.voltageText, unit: "V")
                    InputFieldView(label: String(localized: "field.maxDrop"), text: $viewModel.maxDropPercentText, unit: "%")
                    // cosφ: güç → akım dönüşümü (kW/MW) ve gerilim düşümünün reaktif bileşeni (IEC 60364-5-52 Ek G)
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: "cosφ",
                            text: $viewModel.powerFactorText,
                            unit: "",
                            isValueAllowed: viewModel.isPowerFactorValid
                        )
                        InputFieldView(
                            label: String(localized: "field.cableReactance"),
                            text: $viewModel.reactancePerKmText,
                            unit: "Ω/km",
                            isValueAllowed: viewModel.isReactanceValid
                        )
                    }
                }

                // Taşıma kapasitesi koşulları (IEC 60364-5-52)
                VStack(spacing: AppTheme.Spacing.large) {
                    UnitPickerView(
                        title: String(localized: "field.insulation"),
                        selection: $viewModel.insulation,
                        labelProvider: { $0.title }
                    )
                    UnitPickerView(
                        title: String(localized: "field.installMethod"),
                        selection: $viewModel.installMethod,
                        labelProvider: { $0.title }
                    )
                    HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                        InputFieldView(
                            label: String(localized: "field.ambientTemp") + " (10–60 °C)",
                            text: $viewModel.ambientTempText, unit: "°C",
                            isValueAllowed: viewModel.ambientTemp != nil
                        )
                        InputFieldView(
                            label: String(localized: "field.circuitCount") + " (1–20)",
                            text: $viewModel.circuitCountText, unit: "",
                            isValueAllowed: viewModel.circuitCount != nil
                        )
                    }
                }

                CalculateButton(
                    title: String(localized: "action.calculate"),
                    isEnabled: viewModel.canCalculate,
                    didSucceed: { viewModel.recommendedSection != nil }
                ) {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                        viewModel.calculate()
                    }
                    if viewModel.recommendedSection != nil {
                        viewModel.saveToHistory(modelContext: modelContext)
                    }
                }

                if viewModel.hasCalculated {
                    if let display = viewModel.sectionDisplay, let sizing = viewModel.sizing {
                        ResultCardView(
                            title: String(localized: "result.recommendedSection"),
                            value: display,
                            unit: "mm²",
                            formula: resultFormula(sizing)
                        )
                        .id("cableResult")
                    } else {
                        WarningNoteView(text: String(localized: "cable.warning.outOfRange"))
                    }
                }

                AssumptionNoteView(text: String(localized: "assumption.cableSection"))
            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
#if DEBUG
        .task {
            // Ekran görüntüsü: sonuç kartına kaydır
            if ProcessInfo.processInfo.arguments.contains("scrollToResults") {
                try? await Task.sleep(for: .seconds(1))
                proxy.scrollTo("cableResult", anchor: .bottom)
            }
        }
#endif
        }
        .hideKeyboardOnTap()
        .navigationTitle(String(localized: "category.cableSection"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "action.clear"), action: viewModel.clear)
            }
        }
    }

    private func resultFormula(_ sizing: CableSizingResult) -> String {
        var lines: [String] = []
        if viewModel.inputMode == .power, let current = viewModel.designCurrent {
            let formula = PowerEngine.currentFormula(unit: viewModel.powerUnit, isThreePhase: viewModel.phaseConfig == .threePhase)
            lines.append("\(formula) = \(current.formatted2) A")
        }
        if sizing.parallelCount > 1 {
            lines.append(String(format: String(localized: "cable.parallelNote"), sizing.parallelCount))
        }
        lines.append(String(
            format: String(localized: "cable.result.ampacity"),
            sizing.currentPerConductor.formatted2, sizing.correctedAmpacity.formatted2
        ) + "  (kT \(sizing.tempFactor.formatted2) · kG \(sizing.groupFactor.formatted2))")
        lines.append(String(
            format: String(localized: "cable.result.voltageDrop"),
            sizing.voltageDropPercent.formattedPercent(),
            (Double(localizedInput: viewModel.maxDropPercentText) ?? 0).formattedPercent()
        ))
        lines.append(String(localized: sizing.governedBy == .ampacity
            ? "cable.result.governedByAmpacity"
            : "cable.result.governedByVoltageDrop"))
        return lines.joined(separator: "\n")
    }
}

/// Sonucun yanında gösterilen sarı uyarı — sessizce boş sonuç yerine
struct WarningNoteView: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.medium) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(AppTheme.Brand.amber)
            Text(text)
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppTheme.Spacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.Brand.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
        .accessibilityElement(children: .combine)
    }
}

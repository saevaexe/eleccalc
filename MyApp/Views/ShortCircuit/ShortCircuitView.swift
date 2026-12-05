import SwiftUI
import SwiftData

struct ShortCircuitView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = ShortCircuitViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.extraLarge) {
                // Kaynak: şebeke + trafo
                VStack(spacing: AppTheme.Spacing.large) {
                    InputFieldView(
                        label: String(localized: "field.systemVoltage"),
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
                        value: (result.ik3Max / 1000).formatted2,
                        unit: "kA",
                        formula: "Ik3 = c_max × U / (√3 × |Zk|)\nc_max \(result.cMax.formatted2) · K_T \(result.transformerCorrection.formatted2) · |Zk| \((result.impedance3Max.magnitude * 1000).formatted2) mΩ"
                    )
                    ResultCardView(
                        title: String(localized: "sc.result.peak3"),
                        value: (result.peak / 1000).formatted2,
                        unit: "kA",
                        formula: "ip = κ × √2 × Ik3,  κ = \(1.02.formatted2) + \(0.98.formatted2)·e^(−3R/X) = \(result.kappa.formatted2)"
                    )
                    // Nominal ρ20/S ile tahmin: doğrulanmış üst sınır değil (ELC-021)
                    WarningNoteView(text: String(localized: "sc.warning.maxEstimate"))
                    ResultCardView(
                        title: String(localized: "sc.result.ik1max"),
                        value: (result.ik1Max / 1000).formatted2,
                        unit: "kA",
                        formula: "Ik1 = c_max × U0 / |⅔ZQ + K_T·ZT + Zf + ZPE|"
                    )
                    ResultCardView(
                        title: String(localized: "sc.result.ik1min"),
                        value: (result.ik1Min / 1000).formatted2,
                        unit: "kA",
                        formula: ik1MinFormula(result)
                    )
                    if result.minimumBasis == .estimated {
                        WarningNoteView(text: String(localized: "sc.warning.minEstimated"))
                    }
                }

                AssumptionNoteView(text: String(localized: "assumption.shortCircuit"))
            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .hideKeyboardOnTap()
        .navigationTitle(String(localized: "category.shortCircuit"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "action.clear"), action: viewModel.clear)
            }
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

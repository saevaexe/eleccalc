import SwiftUI
import SwiftData

struct CircuitVerificationView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = CircuitVerificationViewModel()
    @State private var protectionExpanded = true
    @State private var sourceExpanded = true
    private let resultsID = "circuit-results"
    var showsSample = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.extraLarge) {
                    loadFields
                    cableFields
                    protectionFields
                    sourceFields
                    CalculateButton(
                        title: String(localized: "action.calculate"),
                        isEnabled: viewModel.canCalculate,
                        didSucceed: { viewModel.result != nil }
                    ) {
                        viewModel.calculate()
                        viewModel.saveToHistory(modelContext: modelContext)
                    }
                    if let result = viewModel.result {
                        resultCards(result).id(resultsID)
                    } else if viewModel.calculationFailed {
                        WarningNoteView(text: String(localized: "circuit.warning.calculation"))
                    }
                    AssumptionNoteView(text: String(localized: "assumption.circuitVerification"))
                }
                .padding()
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .hideKeyboardOnTap()
            .onChange(of: viewModel.result != nil) { _, hasResult in
                guard hasResult, !showsSample else { return }
                withAnimation { proxy.scrollTo(resultsID, anchor: .top) }
            }
#if DEBUG
            .task {
                guard showsSample, viewModel.result == nil else { return }
                viewModel.loadScreenshotSample()
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                let showLowerCards = ProcessInfo.processInfo.arguments.contains("--circuit-results-end")
                proxy.scrollTo(resultsID, anchor: showLowerCards ? .bottom : .top)
            }
#endif
        }
        .navigationTitle(CalculationCategory.circuitVerification.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "action.clear")) { viewModel.form = .init() }
            }
        }
    }

    private var loadFields: some View {
        @Bindable var model = viewModel
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            Text(String(localized: "circuit.load")).font(.headline)
            UnitPickerView(title: String(localized: "phase.title"), selection: $model.form.phase) { $0.title }
            UnitPickerView(title: String(localized: "cable.inputMode"), selection: $model.form.inputMode) { $0.title }
            if model.form.inputMode == .current {
                field("field.current", $model.form.current, "A", valid: model.positive(model.form.current) != nil)
            } else {
                PowerInputFields(
                    powerText: $model.form.power, powerUnit: $model.form.powerUnit,
                    powerFactorText: $model.form.powerFactor, showsPowerFactor: false
                )
            }
            HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                field("cosφ", $model.form.powerFactor, "", valid: model.powerFactor != nil)
                field("field.maxDrop", $model.form.dropLimit, "%", valid: model.dropLimit != nil)
            }
            if model.form.phase == .singlePhase, let voltage = model.loadVoltage {
                Text("U₀ = U / √3 = \(voltage.formatted2) V")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var cableFields: some View {
        @Bindable var model = viewModel
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            Text(String(localized: "shortCircuit.cableSection")).font(.headline)
            UnitPickerView(title: String(localized: "material.title"), selection: $model.form.material) { $0.title }
            UnitPickerView(title: String(localized: "field.insulation"), selection: $model.form.insulation) { $0.title }
            UnitPickerView(title: String(localized: "field.installMethod"), selection: $model.form.method) { $0.title }
            HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                InputFieldView(label: String(localized: "field.ambientTemp") + " (10–60 °C)",
                               text: $model.form.ambientTemp, unit: "°C", isValueAllowed: model.ambientTemp != nil)
                InputFieldView(label: String(localized: "field.circuitCount") + " (1–20)",
                               text: $model.form.circuitCount, unit: "", isValueAllowed: model.circuitCount != nil)
            }
            HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                field("field.cableLength", $model.form.length, "m", valid: model.positive(model.form.length) != nil)
                field("field.cableReactance", $model.form.reactance, "Ω/km", valid: model.reactance != nil)
            }
            HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                field("sc.phaseSection", $model.form.phaseSection, "mm²", valid: model.phaseSection != nil)
                field("sc.peSection", $model.form.peSection, "mm²",
                      placeholder: String(localized: "sc.peSection.placeholder"), valid: model.peSection != nil)
            }
            Button(String(localized: "circuit.suggestSection"), systemImage: "ruler") {
                model.suggestSection()
            }
            .buttonStyle(.bordered)
            .disabled(!model.canSuggest)
            if let warning = model.suggestionWarning {
                WarningNoteView(text: String(localized: warning == .parallel
                    ? "circuit.warning.parallel" : "circuit.warning.noSection"))
            }
        }
    }

    private var protectionFields: some View {
        @Bindable var model = viewModel
        return DisclosureGroup(isExpanded: $protectionExpanded) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                Picker(String(localized: "sc.device"), selection: $model.form.device) {
                    ForEach(ProtectionDeviceChoice.allCases.filter { $0 != .none }, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel(String(localized: "sc.device"))
                HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                    field("sc.rating", $model.form.rating, "A", valid: model.rating != nil)
                    if model.form.device == .mccb {
                        optionalField("sc.instantaneousSetting", $model.form.instantaneousSetting, "A")
                    }
                }
                optionalField(model.form.device == .fuseGG ? "sc.breakingCapacity.fuse" : "sc.breakingCapacity",
                              $model.form.breakingCapacity, "kA")
                optionalField("sc.letThrough", $model.form.letThrough, "A²s")
            }
            .padding(.top, AppTheme.Spacing.large)
        } label: {
            Text(String(localized: "sc.protection.section")).font(.headline)
        }
    }

    private var sourceFields: some View {
        @Bindable var model = viewModel
        return DisclosureGroup(isExpanded: $sourceExpanded) {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                    field("circuit.lineVoltage", $model.form.voltage, "V", valid: model.lineVoltage != nil)
                    field("field.transformerPower", $model.form.transformerKVA, "kVA",
                          valid: model.positive(model.form.transformerKVA) != nil)
                }
                UnitPickerView(title: String(localized: "sc.tolerance"), selection: $model.form.tolerance) { $0.title }
                HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                    field("field.ukPercent", $model.form.ukPercent, "%", valid: model.ukPercent != nil)
                    field("sc.loadLoss", $model.form.loadLoss, "kW", placeholder: String(localized: "field.optional"),
                          valid: model.isLoadLossValid)
                }
                HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                    optionalField("sc.networkMax", $model.form.networkMax, "MVA")
                    field("sc.networkMin", $model.form.networkMin, "MVA", placeholder: String(localized: "field.optional"),
                          valid: model.isNetworkMinValid)
                }
                optionalField("sc.verifiedMaximum", $model.form.verifiedMaximum, "kA")
            }
            .padding(.top, AppTheme.Spacing.large)
        } label: {
            Text(String(localized: "circuit.source")).font(.headline)
        }
    }

    private func field(
        _ key: String.LocalizationValue, _ binding: Binding<String>, _ unit: String,
        placeholder: String = "0", valid: Bool
    ) -> some View {
        InputFieldView(label: String(localized: key), text: binding, unit: unit,
                       placeholder: placeholder, isValueAllowed: valid)
    }

    private func optionalField(_ key: String.LocalizationValue, _ binding: Binding<String>, _ unit: String) -> some View {
        field(key, binding, unit, placeholder: String(localized: "field.optional"),
              valid: viewModel.validOptional(binding.wrappedValue))
    }

    private func resultCards(_ result: CircuitVerificationResult) -> some View {
        let cards = checks(result)
        let ordered = cards.filter { $0.verdict == .notSatisfied } + cards.filter { $0.verdict != .notSatisfied }
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            summary(result.status)
            ForEach(ordered, id: \.title) { card in
                ProtectionVerdictCard(title: card.title, verdict: card.verdict, satisfiedKey: card.satisfiedKey,
                                      detail: card.detail, note: card.note)
            }
        }
    }

    private func summary(_ status: CircuitVerificationResult.Status) -> some View {
        let icon: String
        let color: Color
        switch status {
        case .satisfied: icon = "checkmark.circle.fill"; color = .green
        case .notSatisfied: icon = "xmark.octagon.fill"; color = .red
        case .partiallyVerified: icon = "questionmark.circle.fill"; color = AppTheme.Brand.amber
        }
        return Label(status.title, systemImage: icon)
            .font(.title2.bold())
            .foregroundStyle(color)
            .padding(AppTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large))
            .accessibilityAddTraits(.isHeader)
    }

    private struct Check {
        let title: String
        let verdict: ProtectionVerdict
        let detail: String
        var satisfiedKey: String.LocalizationValue = "sc.verdict.satisfiedModel"
        var note: String? = nil
    }

    private func checks(_ result: CircuitVerificationResult) -> [Check] {
        let rating = (viewModel.rating ?? 0).formatted2
        let overloadFactor = 1.45.formatted2
        let overload = """
        IEC 60364-4-43 §433.1
        Ib ≤ In ≤ Iz · I₂ ≤ \(overloadFactor) × Iz
        Ib \(result.loadCurrent.formatted2) A · In \(rating) A · Iz \(result.ampacity.formatted2) A
        I₂ \(result.conventionalTripCurrent.formatted2) A · \(overloadFactor) × Iz \((1.45 * result.ampacity).formatted2) A
        """
        let dropLimit = (viewModel.dropLimit ?? 0).formattedPercent()
        let drop = "IEC 60364-5-52 · " + String(localized: "circuit.annexG") + "\n"
            + String(format: String(localized: "cable.result.voltageDrop"), result.voltageDropPercent.formattedPercent(), dropLimit)
        let estimateMark = result.fault.minimumBasis == .estimated ? "≈" : "="
        var trip = "IEC 60364-4-41 §411.4.4\nIk1 min \(estimateMark) \(result.fault.ik1Min.formatted2) A"
        if let threshold = result.instantaneousTripCurrent {
            trip += " · Ia \(threshold.formatted2) A\nIa ≤ Ik1 min"
        }
        let tripNote: String?
        if result.instantaneous == .notSatisfied {
            tripNote = String(localized: "sc.note.belowInstantaneous")
        } else if viewModel.form.device == .mccb, result.instantaneous == .satisfied {
            tripNote = String(localized: "sc.note.mccbTime")
        } else {
            tripNote = nil
        }
        let thermalResult = result.thermal
        var thermal = "IEC 60364-4-43 §434.5.2\nk²S² ≥ I²t\n" + String(
            format: String(localized: "sc.check.thermal.detail"),
            thermalResult.withstandPhase.formatted2, thermalResult.kPhase.formatted2,
            thermalResult.withstandPE.formatted2, thermalResult.kPE.formatted2
        )
        if let i2t = viewModel.letThroughI2t { thermal += "\nI²t \(i2t.formatted2) A²s" }
        return [
            Check(title: String(localized: "circuit.check.overload"), verdict: result.overload, detail: overload),
            Check(title: String(localized: "result.voltageDrop"), verdict: result.voltageDrop, detail: drop),
            Check(title: String(localized: "sc.check.disconnection"), verdict: result.instantaneous, detail: trip, note: tripNote),
            Check(title: String(localized: "sc.check.thermal"), verdict: thermalResult.verdict, detail: thermal,
                  satisfiedKey: "sc.verdict.satisfiedData"),
            Check(title: String(localized: "sc.check.breaking"), verdict: result.breakingCapacity, detail: breakingDetail(result),
                  satisfiedKey: "sc.verdict.satisfiedData")
        ]
    }

    private func breakingDetail(_ result: CircuitVerificationResult) -> String {
        let estimate = (result.originIk3Max / 1000).formatted2
        let comparison: String
        if let capacity = viewModel.capacityKA {
            if let verified = viewModel.verifiedKA {
                comparison = String(format: String(localized: "sc.check.breaking.detailVerified"),
                                    capacity.formatted2, verified.formatted2, estimate)
            } else {
                comparison = String(format: String(localized: "sc.check.breaking.detail"), capacity.formatted2, estimate)
            }
        } else {
            comparison = String(format: String(localized: "circuit.breaking.estimate"), estimate)
        }
        let cableEnd = String(format: String(localized: "circuit.breaking.cableEnd"), (result.fault.ik3Max / 1000).formatted2)
        return "IEC 60364-4-43 §434.5.1\n" + comparison + "\n" + cableEnd
    }
}

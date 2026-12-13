import SwiftUI
import SwiftData

struct CircuitVerificationView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel = CircuitVerificationViewModel()
    @State private var protectionExpanded = true
    @State private var sourceExpanded = true
    @State private var showReport = false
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
        .sheet(isPresented: $showReport) {
            if let result = viewModel.result {
                CircuitReportSheet(form: viewModel.form, result: result)
            }
        }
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
                    if model.form.device == .mcbD {
                        field("sc.dUpperMultiple", $model.form.dUpperMultiple, "× In",
                              placeholder: String(localized: "field.optional"), valid: model.isDUpperMultipleValid)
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
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            summary(result)
            ForEach(CircuitVerificationReport.makeConditions(form: viewModel.form, result: result), id: \.title) { card in
                ProtectionVerdictCard(title: card.title, verdict: card.verdict, satisfiedKey: card.satisfiedKey,
                                      detail: card.detail, note: card.note)
            }
            Button(String(localized: "report.button"), systemImage: "doc.richtext") {
                showReport = true
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)
        }
    }

    private func summary(_ result: CircuitVerificationResult) -> some View {
        let icon: String
        let color: Color
        let status = result.status
        switch status {
        case .satisfied: icon = "checkmark.circle.fill"; color = .green
        case .notSatisfied: icon = "xmark.octagon.fill"; color = .red
        case .partiallyVerified: icon = "questionmark.circle.fill"; color = AppTheme.Brand.amber
        }
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.regular) {
            Label(status.title, systemImage: icon)
                .font(.title2.bold())
                .foregroundStyle(color)
            if let note = CircuitVerificationReport.summaryNote(result) {
                Text(note)
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
            .padding(AppTheme.Spacing.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large))
            .accessibilityAddTraits(.isHeader)
    }
}

/// F4: proje adını sorar, PDF'i üretir, paylaşım sayfasını açar.
struct CircuitReportSheet: View {
    let form: CircuitVerificationViewModel.Form
    let result: CircuitVerificationResult
    @AppStorage(CircuitVerificationReport.companyKey) private var company = ""
    @AppStorage(CircuitVerificationReport.preparedByKey) private var preparedBy = ""
    @Environment(\.dismiss) private var dismiss
    @State private var project = ""
    @State private var fileURL: URL?
    @State private var failed = false

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                TextInputFieldView(label: String(localized: "report.project"), text: $project,
                                   placeholder: String(localized: "field.optional"))
                    .onChange(of: project) { _, _ in fileURL = nil }
                if company.isEmpty && preparedBy.isEmpty {
                    Text(String(localized: "report.settingsHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let fileURL {
                    ShareLink(item: fileURL) {
                        Label(String(localized: "action.share"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(String(localized: "report.generate"), systemImage: "doc.richtext") { generate() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                }
                if failed {
                    WarningNoteView(text: String(localized: "report.failed"))
                }
                Spacer()
            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
            .navigationTitle(String(localized: "report.button"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action.close")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func generate() {
        let date = Date()
        let report = CircuitVerificationReport(
            form: form, result: result,
            metadata: .init(project: project, company: company, preparedBy: preparedBy, date: date, appVersion: appVersion)
        )
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(CircuitVerificationReport.fileName(project: project, date: date))
        do {
            try PDFReportRenderer.render(report).write(to: url, options: .atomic)
            fileURL = url
            failed = false
            Analytics.capture("pdf_export", ["tool": CalculationCategory.circuitVerification.rawValue])
        } catch {
            failed = true
        }
    }
}

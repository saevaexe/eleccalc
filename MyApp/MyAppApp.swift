import SwiftUI
import SwiftData
#if DEBUG
import PDFKit
#endif

@main
struct MyAppApp: App {
    @State private var onboardingVM = OnboardingViewModel()
    @State private var showOnboarding: Bool = false
    @State private var showSplash: Bool = true
    @State private var pendingCategory: CalculationCategory?
    @State private var subscriptionManager = SubscriptionManager.shared

    init() {
        Analytics.configure()
    }

    var body: some Scene {
        WindowGroup {
#if DEBUG
            if let screenshotScene = ScreenshotScene.current {
                ScreenshotRootView(scene: screenshotScene)
                    .environment(subscriptionManager)
            } else {
                mainContent
            }
#else
            mainContent
#endif
        }
        .modelContainer(for: CalculationRecord.self)
    }

    private var mainContent: some View {
        ZStack {
            ContentView(pendingCategory: $pendingCategory)
                .environment(subscriptionManager)
                .fullScreenCover(isPresented: $showOnboarding) {
                    OnboardingView(viewModel: onboardingVM, onComplete: {
                        showOnboarding = false
                    }, onOpenCategory: { category in
                        showOnboarding = false
                        pendingCategory = category
                    })
                    .environment(subscriptionManager)
                }
                .task {
                    await subscriptionManager.loadProducts()
                }
                .task {
                    await subscriptionManager.listenForTransactions()
                }

            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            Task { await Analytics.loadStorefront() }
            SpotlightIndexer.indexAll()
            try? await Task.sleep(for: .seconds(0.9))
            withAnimation(.easeOut(duration: 0.3)) {
                showSplash = false
            }
            // Onboarding, splash fade'i bittikten sonra sunulmalı — cover splash'in üstüne binmesin
            try? await Task.sleep(for: .seconds(0.35))
            showOnboarding = !UserDefaults.standard.bool(forKey: OnboardingViewModel.hasCompletedKey)
            // Tanıtım her gösterildiğinde (tamamlanana kadar her açılışta) gönderilir; kurulum sayısı
            // değildir, kurulumlar ASC'den okunur.
            if showOnboarding { Analytics.capture("onboarding_view") }
        }
    }
}

#if DEBUG
private enum ScreenshotScene: String {
    case home
    case cableSection
    case voltageDrop
    case transformer
    case breakerSelection
    case shortCircuit
    case circuitVerification
    case circuitReport
    case formulaReference
    case history
    case settings
    case paywall

    static var current: ScreenshotScene? {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--screenshot-scene"),
           arguments.indices.contains(index + 1) {
            return ScreenshotScene(rawValue: arguments[index + 1])
        }
        if let value = ProcessInfo.processInfo.environment["ELECCALC_SCREENSHOT_SCENE"] {
            return ScreenshotScene(rawValue: value)
        }
        return nil
    }
}

private struct ScreenshotRootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var pendingCategory: CalculationCategory?
    let scene: ScreenshotScene

    var body: some View {
        Group {
            switch scene {
            case .home:
                ContentView(pendingCategory: $pendingCategory)
            case .cableSection:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.cableSection])
            case .voltageDrop:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.voltageDrop])
            case .transformer:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.transformer])
            case .breakerSelection:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.breakerSelection])
            case .shortCircuit:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.shortCircuit])
            case .circuitVerification:
                NavigationStack { CircuitVerificationView(showsSample: true) }
            case .circuitReport:
                ScreenshotReportView()
            case .formulaReference:
                ContentView(pendingCategory: $pendingCategory, initialPath: [.formulaReference])
            case .history:
                ContentView(pendingCategory: $pendingCategory, initialTab: 1)
            case .settings:
                ContentView(pendingCategory: $pendingCategory, initialTab: 2)
            case .paywall:
                ScreenshotPaywallView()
            }
        }
        .task(id: scene) {
            seedModelContext()
        }
    }

    private func seedModelContext() {
        guard scene != .circuitVerification, scene != .circuitReport else { return }
        try? modelContext.delete(model: CalculationRecord.self)
        guard scene == .history || scene == .home else { return }

        let rows: [(CalculationCategory, String, String)] = [
            (.cableSection, "I=125A, L=42m, Cu", "35 mm²"),
            (.transformer, "S=630 kVA, P=420 kW", "\(String(localized: "result.loadingRate")) = \(78.43.formattedPercent())"),
            (.voltageDrop, "I=80A, L=65m", 2.37.formattedPercent()),
        ]

        for (index, row) in rows.enumerated() {
            let record = CalculationRecord(
                category: row.0,
                title: row.0.title,
                inputSummary: row.1,
                resultSummary: row.2
            )
            record.timestamp = Calendar.current.date(byAdding: .hour, value: -index, to: .now) ?? .now
            record.isFavorite = index == 0
            modelContext.insert(record)
        }
        try? modelContext.save()
    }
}

/// Örnek devre doğrulama raporunu PDF olarak üretip tam sayfa gösterir (paylaşım önizlemesindeki görüntü).
/// Proje/firma/hazırlayan: --report-project, --report-company, --report-preparer argümanları.
private struct ScreenshotReportView: View {
    private func argument(_ name: String, default value: String) -> String {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) {
            return arguments[index + 1]
        }
        return value
    }

    private var pdfData: Data? {
        let model = CircuitVerificationViewModel()
        model.loadScreenshotSample()
        guard let result = model.result else { return nil }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let report = CircuitVerificationReport(
            form: model.form, result: result,
            metadata: .init(
                project: argument("--report-project", default: "Workshop B – Compressor feeder"),
                company: argument("--report-company", default: "Northline Electrical"),
                preparedBy: argument("--report-preparer", default: "J. Martin"),
                date: .now, appVersion: "\(version) (\(build))"
            )
        )
        return PDFReportRenderer.render(report)
    }

    var body: some View {
        if let pdfData {
            ScreenshotPDFView(data: pdfData)
                .ignoresSafeArea(edges: .bottom)
                .background(Color(.systemGray5))
        }
    }
}

private struct ScreenshotPDFView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = PDFDocument(data: data)
        view.autoScales = true
        view.displayMode = .singlePage
        view.backgroundColor = .systemGray5
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}

private struct ScreenshotPaywallView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    headerSection
                    featuresSection
                    proValueSection
                    purchaseButton
                }
                .padding()
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            HStack(spacing: AppTheme.Spacing.regular) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
                        .fill(AppTheme.Brand.amber.gradient)
                    Image(systemName: "bolt.fill")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                    Text(String(localized: "paywall.badge"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.Brand.amber)
                        .textCase(.uppercase)
                    Text("ElecCalc PRO")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                }

                Spacer()
            }

            Text(String(localized: "paywall.title"))
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
                .lineLimit(3)
                .minimumScaleFactor(0.82)

            Text(String(localized: "paywall.subtitle"))
                .font(.subheadline)
                .foregroundStyle(AppTheme.Brand.coolText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [AppTheme.Brand.ink, AppTheme.Brand.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
        )
    }

    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            Text(String(localized: "paywall.includedTitle"))
                .font(.headline)

            VStack(spacing: AppTheme.Spacing.regular) {
                featureRow(CalculationCategory.circuitVerification.iconName, String(localized: "paywall.pro.verify"), color: .teal)
                featureRow("doc.richtext.fill", String(localized: "paywall.pro.report"), color: AppTheme.Brand.electricBlue)
                featureRow("bolt.horizontal.circle.fill", String(localized: "paywall.pro.protection"), color: AppTheme.Brand.amber)
                featureRow("gearshape.2.fill", String(localized: "paywall.pro.tools"), color: .indigo)
            }

            Label(String(localized: "paywall.freeNote"), systemImage: "checkmark.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
        )
    }

    private func featureRow(_ systemImage: String, _ text: String, color: Color) -> some View {
        HStack(spacing: AppTheme.Spacing.regular) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var proValueSection: some View {
        HStack(spacing: AppTheme.Spacing.regular) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(AppTheme.Brand.electricBlue)

            VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                Text(String(localized: "paywall.bestValue"))
                    .font(.headline)
                Text(String(localized: "paywall.plan.yearlySubtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 86)
        .padding(16)
        .background(
            AppTheme.Brand.electricBlue.opacity(0.10),
            in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                .stroke(AppTheme.Brand.electricBlue, lineWidth: 2)
        )
    }

    private var purchaseButton: some View {
        Text(String(localized: "paywall.subscribe"))
            .font(.headline)
        .frame(maxWidth: .infinity)
        .padding()
        .background(AppTheme.Brand.electricBlue.gradient)
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
        .shadow(color: AppTheme.Brand.electricBlue.opacity(0.24), radius: 14, y: 8)
    }

}
#endif

// Splash: onboarding'deki marka markıyla aynı görsel dil (accent gradient + bolt.fill).
// MyAppApp.swift içinde tutuluyor — pbxproj'a dosya eklememek için.
private struct SplashView: View {
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            VStack(spacing: AppTheme.Spacing.large) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
                        .fill(.accent.gradient)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 96, height: 96)

                Text(String(localized: "app.title"))
                    .font(.title.bold())
            }
            .scaleEffect(appeared ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                appeared = true
            }
        }
    }
}

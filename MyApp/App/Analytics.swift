import Foundation
import StoreKit
import SwiftUI

/// Anonim ürün ölçümü (PostHog, portföy projesi). SDK yok: olaylar tek tek HTTP ile gider.
/// Elektrik girdileri, proje/firma adı ve serbest metin GÖNDERİLMEZ — yalnız olay adı,
/// araç kimliği ve aşağıdaki sabit etiketler. Anahtar boşsa (Secrets.xcconfig yok) kapalıdır.
@MainActor
enum Analytics {
    private static let apiKey = Bundle.main.object(forInfoDictionaryKey: "PostHogAPIKey") as? String ?? ""
    private static let endpoint = URL(string: "https://eu.i.posthog.com/i/v0/e/")!
    private static let distinctIDKey = "analytics.distinctID"
    private static let firstOpenKey = "analytics.firstOpenSent"

    private static var isEnabled: Bool {
        #if DEBUG
        return false
        #else
        return !apiKey.isEmpty && !apiKey.hasPrefix("$(")
        #endif
    }

    private static var distinctID: String {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: distinctIDKey) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: distinctIDKey)
        return id
    }

    static func capture(_ event: String, _ properties: [String: Any] = [:]) {
        guard isEnabled else { return }
        var props = properties
        // Portföy etiketleri en son yazılır, çağıranın özellikleriyle ezilemez.
        props["app"] = "eleccalc"
        props["platform"] = "ios"
        props["app_platform"] = "eleccalc_ios"
        props["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        props["app_language"] = Bundle.main.preferredLocalizations.first ?? ""
        props["region"] = Locale.current.region?.identifier ?? ""
        props["is_pro"] = SubscriptionManager.shared.hasFullAccess
        props["$lib"] = "eleccalc-ios"
        props["$process_person_profile"] = false

        let body: [String: Any] = [
            "api_key": apiKey,
            "event": event,
            "distinct_id": distinctID,
            "properties": props,
            "timestamp": ISO8601DateFormatter().string(from: Date())
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        URLSession.shared.dataTask(with: request).resume()
    }

    /// Kurulum başına bir kez. 1.4.1'e güncelleyen mevcut kullanıcılar da bir kez gönderir;
    /// `existing_user` onları yeni kurulumlardan ayırır.
    static func captureFirstOpenIfNeeded() {
        let defaults = UserDefaults.standard
        guard isEnabled, !defaults.bool(forKey: firstOpenKey) else { return }
        defaults.set(true, forKey: firstOpenKey)
        capture("first_open", ["existing_user": defaults.bool(forKey: OnboardingViewModel.hasCompletedKey)])
    }

    /// Doğrulanmış işlemden; deneme tıklamadan değil, işlemin teklif tipinden sayılır.
    static func capturePurchase(_ transaction: StoreKit.Transaction) {
        let isTrial: Bool
        if #available(iOS 17.2, *) {
            isTrial = transaction.offer?.type == .introductory
        } else {
            isTrial = transaction.offerType == .introductory
        }
        capture(isTrial ? "trial_start" : "purchase_success", [
            "product_id": transaction.productID,
            "store_environment": transaction.environment.rawValue
        ])
    }
}

private struct AnalyticsToolKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    /// Açık hesaplayıcının kimliği (CalculationCategory.rawValue); CalculateButton olayları için.
    var analyticsTool: String {
        get { self[AnalyticsToolKey.self] }
        set { self[AnalyticsToolKey.self] = newValue }
    }
}

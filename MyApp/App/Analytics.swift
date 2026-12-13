import Foundation
import PostHog
import StoreKit
import SwiftUI

/// Anonim ürün ölçümü: PostHog SDK, portföyün tek EU projesi (Çeyizim ve Ödeme Takvimi ile aynı model).
///
/// - Olaylar `app` / `platform` / `app_platform` etiketiyle ayrılır; etiketler çağıranın özelliklerinden
///   sonra yazılır, ezilemez.
/// - Kimlik bağlanmaz (identify yok), kişi profili oluşmaz (`identifiedOnly`). SDK cihazda rastgele bir
///   anonim kimlik ve gönderilmeyi bekleyen olay kuyruğu tutar.
/// - Ekran, dokunma, yaşam döngüsü yakalama ve oturum kaydı kapalı.
/// - GeoIP kapalı (disableGeoIp); ülke bilgisi mağaza ülkesinden gelir.
/// - Elektrik girdileri, sonuçlar, proje/firma adı ve serbest metin gönderilmez.
/// - Kullanıcı Ayarlar › Anonim kullanım verisi ile kapatabilir (SDK optOut).
/// - Yalnız Release derlemesinde ve anahtar varsa (Secrets.xcconfig) açılır; Debug ve testlerde boştur.
/// - İlk ödeme ve yenileme istemcide sayılmaz; doğrulanmış sayılar ASC'den okunur.
@MainActor
enum Analytics {
    typealias Transport = (_ event: String, _ properties: [String: Any]) -> Void

    /// nil = kapalı. `configure()` gerçek taşıyıcıyı kurar; testler kaydedici verir.
    static var transport: Transport?
    /// Yalnız kullanıcı tercihi için; testler ayrı suite verir.
    static var defaults: UserDefaults = .standard
    static let optOutKey = "analytics.optOut"
    /// Mağaza ülkesi (StoreKit), açılışta bir kez okunur; okunana kadar "unknown".
    static var storefront = "unknown"

    static var isOptedOut: Bool {
        get { defaults.bool(forKey: optOutKey) }
        set {
            defaults.set(newValue, forKey: optOutKey)
            guard transport != nil, isSDKConfigured else { return }
            if newValue { PostHogSDK.shared.optOut() } else { PostHogSDK.shared.optIn() }
        }
    }

    private static var isSDKConfigured = false

    static func configure(bundle: Bundle = .main) {
        #if DEBUG
        return
        #else
        let key = bundle.object(forInfoDictionaryKey: "PostHogAPIKey") as? String ?? ""
        guard !key.isEmpty, !key.hasPrefix("$(") else { return }
        let config = PostHogConfig(apiKey: key, host: "https://eu.i.posthog.com")
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.captureElementInteractions = false
        config.sessionReplay = false
        config.personProfiles = .identifiedOnly
        // Konum IP'den çıkarılmaz; ülke için mağaza ülkesi (storefront) yeterli.
        config.disableGeoIp = true
        config.optOut = isOptedOut
        PostHogSDK.shared.setup(config)
        isSDKConfigured = true
        transport = { event, properties in
            PostHogSDK.shared.capture(event, properties: properties)
        }
        #endif
    }

    static func capture(_ event: String, _ properties: [String: Any] = [:]) {
        guard let transport, !isOptedOut else { return }
        transport(event, eventProperties(properties))
    }

    static func eventProperties(_ properties: [String: Any]) -> [String: Any] {
        var props = properties
        props["app"] = "eleccalc"
        props["platform"] = "ios"
        props["app_platform"] = "eleccalc_ios"
        props["app_version"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        props["app_language"] = Bundle.main.preferredLocalizations.first ?? ""
        props["storefront"] = storefront
        let subscriptions = SubscriptionManager.shared
        props["pro_status"] = subscriptions.entitlementsLoaded
            ? (subscriptions.hasFullAccess ? "pro" : "free")
            : "unknown"
        return props
    }

    static func loadStorefront() async {
        storefront = await Storefront.current?.countryCode ?? "unknown"
    }

    // MARK: - Satın alma

    /// Ücretsiz deneme mi? Ücretli giriş teklifi (pay-as-you-go / pay-up-front) deneme sayılmaz.
    nonisolated static func isFreeTrial(isIntroductory: Bool, isFreeTrialPaymentMode: Bool?) -> Bool {
        guard isIntroductory else { return false }
        // iOS 17.0–17.1'de ödeme modu okunamaz. Varsayım: ElecCalc'ın ASC'deki tek giriş teklifi
        // 7 gün ücretsiz denemedir (aylık + yıllık). ASC'ye ücretli giriş teklifi eklenirse bu varsayım
        // bozulur; o zaman nil için false dönün veya iOS 17.2 altını "intro_unknown" diye ayırın.
        return isFreeTrialPaymentMode ?? true
    }

    /// Doğrulanmış işlemden; deneme tıklamadan değil, işlemin teklifinden sayılır.
    /// `via`: "purchase" (satın alma çağrısı) | "update" (onay bekleyen işlemin sonradan gelmesi).
    static func capturePurchase(_ transaction: StoreKit.Transaction, via: String) {
        let trial: Bool
        if #available(iOS 17.2, *) {
            trial = isFreeTrial(
                isIntroductory: transaction.offer?.type == .introductory,
                isFreeTrialPaymentMode: transaction.offer.map { $0.paymentMode == .freeTrial }
            )
        } else {
            trial = isFreeTrial(isIntroductory: transaction.offerType == .introductory, isFreeTrialPaymentMode: nil)
        }
        capture(trial ? "trial_start" : "purchase_success", [
            "product_id": transaction.productID,
            "store_environment": transaction.environment.rawValue,
            "via": via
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

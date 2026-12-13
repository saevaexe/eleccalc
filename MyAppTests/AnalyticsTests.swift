import XCTest
@testable import ElecCalc

@MainActor
final class AnalyticsTests: XCTestCase {
    private var sent: [[String: Any]] = []
    private var suite: UserDefaults!
    private let suiteName = "AnalyticsTests"
    private var savedTransport: Analytics.Transport?
    private var savedDefaults: UserDefaults!

    override func setUp() async throws {
        savedTransport = Analytics.transport
        savedDefaults = Analytics.defaults
        suite = UserDefaults(suiteName: suiteName)
        suite.removePersistentDomain(forName: suiteName)
        Analytics.defaults = suite
        sent = []
        Analytics.transport = { [weak self] event, properties in
            self?.sent.append(["event": event, "properties": properties])
        }
    }

    override func tearDown() async throws {
        Analytics.transport = savedTransport
        Analytics.defaults = savedDefaults
        suite.removePersistentDomain(forName: suiteName)
    }

    private func properties(_ index: Int = 0) -> [String: Any] {
        sent[index]["properties"] as? [String: Any] ?? [:]
    }

    func testDebugBuildHasNoDefaultTransport() {
        // Testler Debug'da koşar: configure() SDK'yı kurmaz, hiçbir olay ağa çıkamaz.
        XCTAssertNil(savedTransport)
    }

    func testPortfolioTagsCannotBeOverridden() {
        Analytics.capture("tool_open", ["tool": "cableSection", "app": "other", "platform": "android"])
        XCTAssertEqual(sent.count, 1)
        XCTAssertEqual(sent[0]["event"] as? String, "tool_open")
        XCTAssertEqual(properties()["app"] as? String, "eleccalc")
        XCTAssertEqual(properties()["platform"] as? String, "ios")
        XCTAssertEqual(properties()["app_platform"] as? String, "eleccalc_ios")
        XCTAssertEqual(properties()["tool"] as? String, "cableSection")
    }

    func testNoFreeTextProperties() {
        Analytics.capture("pdf_export", ["tool": "circuitVerification"])
        let keys = Set(properties().keys)
        XCTAssertEqual(keys, ["tool", "app", "platform", "app_platform", "app_version",
                              "app_language", "storefront", "pro_status"])
    }

    func testUnknownValuesBeforeLoading() {
        // Haklar ve mağaza ülkesi henüz okunmadıysa yanlış "free"/boş değil "unknown" gider.
        Analytics.storefront = "unknown"
        Analytics.capture("onboarding_view")
        XCTAssertEqual(properties()["storefront"] as? String, "unknown")
        let status = properties()["pro_status"] as? String
        XCTAssertEqual(status, SubscriptionManager.shared.entitlementsLoaded ? "free" : "unknown")
    }

    func testOptOutBlocksEverything() {
        Analytics.isOptedOut = true
        Analytics.capture("tool_open")
        Analytics.capture("paywall_view")
        XCTAssertTrue(sent.isEmpty)

        Analytics.isOptedOut = false
        Analytics.capture("tool_open")
        XCTAssertEqual(sent.count, 1)
    }

    func testFreeTrialClassification() {
        XCTAssertTrue(Analytics.isFreeTrial(isIntroductory: true, isFreeTrialPaymentMode: true))
        XCTAssertFalse(Analytics.isFreeTrial(isIntroductory: true, isFreeTrialPaymentMode: false),
                       "ücretli giriş teklifi deneme sayılmaz")
        XCTAssertFalse(Analytics.isFreeTrial(isIntroductory: false, isFreeTrialPaymentMode: nil))
        XCTAssertFalse(Analytics.isFreeTrial(isIntroductory: false, isFreeTrialPaymentMode: true))
        XCTAssertTrue(Analytics.isFreeTrial(isIntroductory: true, isFreeTrialPaymentMode: nil),
                      "iOS < 17.2: tek giriş teklifi ücretsiz deneme")
    }
}

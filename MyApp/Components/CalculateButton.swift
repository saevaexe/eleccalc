import SwiftUI
import StoreKit

struct CalculateButton: View {
    let title: String
    let isEnabled: Bool
    let didSucceed: () -> Bool
    let action: () -> Void

    @Environment(\.requestReview) private var requestReview
    @Environment(\.analyticsTool) private var analyticsTool
    @State private var successfulCalculationCount = 0

    var body: some View {
        Button {
            action()
            guard didSucceed() else { return }
            successfulCalculationCount += 1
            recordSuccessfulCalculationAndMaybeRequestReview()
        } label: {
            HStack(spacing: AppTheme.Spacing.medium) {
                Image(systemName: "equal.circle.fill")
                    .font(.headline)
                Text(title)
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppTheme.Spacing.large)
            .foregroundStyle(.white)
            .background(
                LinearGradient(
                    colors: [AppTheme.Brand.electricBlue, AppTheme.Brand.electricBlue.opacity(0.78)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .sensoryFeedback(.success, trigger: successfulCalculationCount)
        .accessibilityLabel(title)
        .accessibilityHint(isEnabled
            ? String(localized: "accessibility.tapToCalculate")
            : String(localized: "accessibility.fillFieldsFirst"))
    }

    /// Rating stratejisi: yalnız başarılı hesap sonrası, ≥5 hesapta bir kez,
    /// versiyon başına en fazla 1 istek. Paywall akışında bu buton yok —
    /// paywall reddi sonrası asla tetiklenmez.
    private func recordSuccessfulCalculationAndMaybeRequestReview() {
        let defaults = UserDefaults.standard
        let count = defaults.integer(forKey: Self.calcCountKey) + 1
        defaults.set(count, forKey: Self.calcCountKey)
        Analytics.capture("calculation_success", ["tool": analyticsTool, "is_first": count == 1])

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        guard count >= 5, defaults.string(forKey: Self.promptedVersionKey) != version else { return }
        defaults.set(version, forKey: Self.promptedVersionKey)

        // Sonucun görünmesi için kısa gecikme — animasyonun üstüne prompt bindirme
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            requestReview()
        }
    }

    static let calcCountKey = "reviewPrompt.calcCount"
    static let promptedVersionKey = "reviewPrompt.promptedVersion"
}

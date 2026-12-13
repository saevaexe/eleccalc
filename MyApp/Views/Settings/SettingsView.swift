import SwiftUI

struct SettingsView: View {
    @Environment(SubscriptionManager.self) private var subscriptionManager
    @State private var showPaywall = false
    @AppStorage(CircuitVerificationReport.companyKey) private var reportCompany = ""
    @AppStorage(CircuitVerificationReport.preparedByKey) private var reportPreparedBy = ""
    @AppStorage(Analytics.optOutKey) private var analyticsOptOut = false

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppTheme.Spacing.extraLarge) {
                subscriptionHero

                settingsGroup(String(localized: "settings.report")) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
                        TextInputFieldView(label: String(localized: "report.company"), text: $reportCompany,
                                           placeholder: String(localized: "field.optional"))
                        TextInputFieldView(label: String(localized: "report.preparedBy"), text: $reportPreparedBy,
                                           placeholder: String(localized: "field.optional"))
                        Text(String(localized: "settings.report.footer"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, AppTheme.Spacing.regular)
                }

                settingsGroup(String(localized: "settings.feedback")) {
                    settingsLink(
                        String(localized: "settings.sendFeedback"),
                        icon: "envelope.fill",
                        color: AppTheme.Brand.electricBlue,
                        destination: URL(string: "mailto:osman.seven97@icloud.com?subject=ElecCalc%20Feedback")!
                    )
                    rowDivider
                    settingsLink(
                        String(localized: "settings.rateApp"),
                        icon: "star.fill",
                        color: AppTheme.Brand.amber,
                        destination: URL(string: "https://apps.apple.com/app/id6758902534?action=write-review")!
                    )
                }

                settingsGroup(String(localized: "settings.privacy")) {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                        Toggle(String(localized: "settings.analytics"), isOn: Binding(
                            get: { !analyticsOptOut },
                            set: { Analytics.isOptedOut = !$0; analyticsOptOut = !$0 }
                        ))
                        .font(.subheadline.weight(.semibold))
                        Text(String(localized: "settings.analytics.footer"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, AppTheme.Spacing.regular)
                }

                settingsGroup(String(localized: "settings.legal")) {
                    settingsLink(
                        String(localized: "settings.privacyPolicy"),
                        icon: "lock.shield.fill",
                        color: .green,
                        destination: URL(string: "https://saevaexe.github.io/eleccalc/privacy-policy.html")!
                    )
                    rowDivider
                    settingsLink(
                        String(localized: "settings.termsOfUse"),
                        icon: "doc.text.fill",
                        color: .indigo,
                        destination: URL(string: "https://saevaexe.github.io/eleccalc/terms.html")!
                    )
                }

                settingsGroup(String(localized: "settings.about")) {
                    infoRow(String(localized: "settings.version"), value: appVersion)
                    rowDivider
                    infoRow(String(localized: "settings.calculators"), value: "\(CalculationCategory.allCases.count)")
                }

                Text(String(localized: "settings.disclaimer"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, AppTheme.Spacing.large)
            }
            .padding(.horizontal, AppTheme.Spacing.large)
            .padding(.top, AppTheme.Spacing.medium)
            .padding(.bottom, 36)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "tab.settings"))
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView(source: "settings")
        }
    }

    private var subscriptionHero: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AppTheme.Spacing.regular) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                        .fill(AppTheme.Brand.amber.gradient)
                    Image(systemName: "bolt.fill")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                    Text("ElecCalc PRO")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text(String(localized: "settings.subscription"))
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.Brand.coolText)
                }

                Spacer()
                statusBadge
            }

            if !subscriptionManager.isSubscribed {
                Button {
                    showPaywall = true
                } label: {
                    Label(String(localized: "settings.upgradePro"), systemImage: "sparkles")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppTheme.Spacing.regular)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(AppTheme.Brand.electricBlue.gradient)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
            }

            Button {
                Task { await subscriptionManager.restorePurchases() }
            } label: {
                Label(String(localized: "paywall.restore"), systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppTheme.Brand.coolText)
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

    private var statusBadge: some View {
        Text(subscriptionManager.isSubscribed
             ? String(localized: "settings.status.pro")
             : String(localized: "settings.status.free"))
            .font(.caption.weight(.bold))
            .foregroundStyle(subscriptionManager.isSubscribed ? Color.white : AppTheme.Brand.coolText)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                subscriptionManager.isSubscribed
                    ? Color.green.opacity(0.85)
                    : Color.white.opacity(0.10),
                in: Capsule()
            )
    }

    private func settingsGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
            Text(title)
                .textCase(.uppercase)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, AppTheme.Spacing.small)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, AppTheme.Spacing.large)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
            )
        }
    }

    private func settingsLink(
        _ title: String,
        icon: String,
        color: Color,
        destination: URL
    ) -> some View {
        Link(destination: destination) {
            HStack(spacing: AppTheme.Spacing.regular) {
                settingsIcon(icon, color: color)
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack(spacing: AppTheme.Spacing.regular) {
            Text(title)
            Spacer()
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 54)
    }

    private func settingsIcon(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .frame(width: 32, height: 32)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.small))
    }

    private var rowDivider: some View {
        Divider()
            .padding(.leading, 44)
    }
}

import SwiftUI
import SwiftData

struct HomeView: View {
    @State private var viewModel = HomeViewModel()
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(SubscriptionManager.self) private var subscriptionManager
    @Query(sort: \CalculationRecord.timestamp, order: .reverse) private var records: [CalculationRecord]
    @State private var showPaywall = false
    @State private var paywallCategory: CalculationCategory?

    private var recentResults: [CalculationRecord] {
        Array(records.prefix(3))
    }

    private var columns: [GridItem] {
        let count = sizeClass == .regular ? 2 : 1
        return Array(repeating: GridItem(.flexible(), spacing: AppTheme.Spacing.regular), count: count)
    }

    private var sections: [ElectricalToolSection] {
        [
            ElectricalToolSection(
                title: String(localized: "home.section.quick"),
                categories: [.ohmLaw, .power, .unitConverter, .formulaReference]
            ),
            ElectricalToolSection(
                title: String(localized: "home.section.cableProtection"),
                categories: [.cableSection, .circuitVerification, .voltageDrop, .cableAmpacity, .breakerSelection, .shortCircuit]
            ),
            ElectricalToolSection(
                title: String(localized: "home.section.powerSystems"),
                categories: [.transformer, .motorCalc, .compensation, .energyConsumption]
            ),
            ElectricalToolSection(
                title: String(localized: "home.section.field"),
                categories: [.grounding, .lighting]
            )
        ]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.extraLarge) {
                heroPanel

                SearchBarView(
                    text: $viewModel.searchText,
                    placeholder: String(localized: "search.placeholder")
                )

                subscriptionBanner

                if viewModel.searchText.isEmpty {
                    groupedTools
                } else {
                    searchResults
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AppTheme.Spacing.large)
            .padding(.top, AppTheme.Spacing.large)
            .padding(.bottom, AppTheme.Spacing.extraLarge)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "app.title"))
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView(contextCategory: paywallCategory, source: "home")
        }
    }

    private var heroPanel: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            HStack(alignment: .top, spacing: AppTheme.Spacing.large) {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
                    Text(String(localized: "home.hero.eyebrow"))
                        .font(.caption.weight(.heavy))
                        .tracking(1.2)
                        .foregroundStyle(AppTheme.Brand.amber)

                    Text(String(localized: "home.hero.title"))
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .minimumScaleFactor(0.68)

                    Text(String(localized: "home.hero.subtitle"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.Brand.coolText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: AppTheme.Spacing.regular)

                VStack(alignment: .trailing, spacing: AppTheme.Spacing.small) {
                    Text(String(format: String(localized: "home.hero.toolsCount %lld"), Int64(CalculationCategory.allCases.count)))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.12), in: Capsule())

                    Text(verbatim: "IEC")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }

            recentResultStrip
        }
        .padding(AppTheme.Spacing.large)
        .background(
            LinearGradient(
                colors: [AppTheme.Brand.ink, AppTheme.Brand.panel],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
        )
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 118, weight: .black))
                .foregroundStyle(AppTheme.Brand.electricBlue.opacity(0.07))
                .offset(x: 18, y: 24)
                .accessibilityHidden(true)
        }
        .clipped()
    }

    @ViewBuilder
    private var recentResultStrip: some View {
        if recentResults.isEmpty {
            HStack(spacing: AppTheme.Spacing.regular) {
                Image(systemName: "bolt.badge.clock")
                    .foregroundStyle(AppTheme.Brand.amber)
                Text(String(localized: "home.hero.recentEmpty"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer(minLength: 0)
            }
            .padding(AppTheme.Spacing.regular)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
        } else {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                Text(String(localized: "home.hero.recentTitle"))
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.48))

                HStack(spacing: AppTheme.Spacing.regular) {
                    ForEach(recentResults, id: \.id) { record in
                        recentResultLink(record)
                    }
                }
            }
        }
    }

    private func resultTile(_ record: CalculationRecord) -> some View {
        let category = record.calculationCategory
        return VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
            HStack(spacing: 5) {
                Image(systemName: category?.iconName ?? "function")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(category?.color ?? AppTheme.Brand.amber)
                Text(category?.title ?? record.title)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }

            Text(record.resultSummary)
                .font(.footnote.weight(.heavy))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
        .padding(AppTheme.Spacing.regular)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
    }

    @ViewBuilder
    private func recentResultLink(_ record: CalculationRecord) -> some View {
        if let category = record.calculationCategory {
            let locked = category.isPremium && !subscriptionManager.hasFullAccess
            if locked {
                Button { presentPaywall(for: category) } label: {
                    resultTile(record)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: category) {
                    resultTile(record)
                }
                .buttonStyle(.plain)
            }
        } else {
            resultTile(record)
        }
    }

    private var groupedTools: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.large) {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: AppTheme.Spacing.regular) {
                    sectionTitle(section.title)
                    LazyVGrid(columns: columns, spacing: AppTheme.Spacing.regular) {
                        ForEach(section.categories, id: \.id) { category in
                            toolLink(category)
                        }
                    }
                }
            }
        }
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.regular) {
            sectionTitle(String(localized: "home.section.searchResults"))
            LazyVGrid(columns: columns, spacing: AppTheme.Spacing.regular) {
                ForEach(viewModel.filteredCategories, id: \.id) { category in
                    toolLink(category)
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline.weight(.heavy))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func toolLink(_ category: CalculationCategory) -> some View {
        let locked = category.isPremium && !subscriptionManager.hasFullAccess
        if locked {
            Button { presentPaywall(for: category) } label: {
                CategoryCardView(category: category, showProBadge: true)
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: category) {
                CategoryCardView(category: category)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var subscriptionBanner: some View {
        if !subscriptionManager.isSubscribed {
            Button { presentPaywall() } label: {
                HStack(spacing: AppTheme.Spacing.regular) {
                    Image(systemName: "bolt.shield.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AppTheme.Brand.amber)
                        .frame(width: 36, height: 36)
                        .background(AppTheme.Brand.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.small))

                    VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                        Text(String(localized: "home.upgrade.title"))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(.primary)
                        Text(String(localized: "home.upgrade.subtitle"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: AppTheme.Spacing.regular)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.tertiary)
                }
                .padding(AppTheme.Spacing.large)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                        .stroke(Color(.separator).opacity(0.28), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func presentPaywall(for category: CalculationCategory? = nil) {
        paywallCategory = category
        showPaywall = true
    }
}

private struct ElectricalToolSection: Identifiable {
    let title: String
    let categories: [CalculationCategory]
    var id: String { title }
}

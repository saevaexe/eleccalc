import SwiftUI

struct CategoryCardView: View {
    let category: CalculationCategory
    var animationDelay: Double = 0
    var showProBadge: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var isAppearing = false

    var body: some View {
        HStack(spacing: AppTheme.Spacing.regular) {
            Image(systemName: category.iconName)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(category.color)
                .frame(width: 38, height: 38)
                .background(category.color.opacity(colorScheme == .dark ? 0.20 : 0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.small))

            VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                Text(category.title)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(category.subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Spacer(minLength: AppTheme.Spacing.medium)

            if showProBadge {
                ProBadgeView()
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minHeight: 66)
        .padding(.horizontal, AppTheme.Spacing.regular)
        .padding(.vertical, AppTheme.Spacing.medium)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                .stroke(Color(.separator).opacity(0.28), lineWidth: 1)
        }
        .scaleEffect(isAppearing ? 1.0 : 0.96)
        .opacity(isAppearing ? 1.0 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82).delay(animationDelay)) {
                isAppearing = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(category.title). \(category.subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}

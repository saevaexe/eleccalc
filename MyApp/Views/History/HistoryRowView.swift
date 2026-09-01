import SwiftUI

struct HistoryRowView: View {
    let record: CalculationRecord
    var onToggleFavorite: (() -> Void)?
    var onOpen: (() -> Void)?

    var body: some View {
        HStack(spacing: AppTheme.Spacing.regular) {
            Button {
                onOpen?()
            } label: {
                HStack(spacing: AppTheme.Spacing.regular) {
                    if let category = record.calculationCategory {
                        Image(systemName: category.iconName)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(category.color)
                            .frame(width: 38, height: 38)
                            .background(category.color.opacity(0.12), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.small))
                    }

                    VStack(alignment: .leading, spacing: AppTheme.Spacing.small) {
                        Text(record.title)
                            .font(.subheadline.weight(.heavy))
                        Text(record.resultSummary)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.primary)
                        Text(record.inputSummary)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }

                    Spacer(minLength: AppTheme.Spacing.small)

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(record.title). \(record.resultSummary)")

            VStack(alignment: .trailing, spacing: AppTheme.Spacing.small) {
                Button {
                    onToggleFavorite?()
                } label: {
                    Image(systemName: record.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(record.isFavorite ? .yellow : .gray)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(record.isFavorite
                    ? String(localized: "accessibility.removeFavorite")
                    : String(localized: "accessibility.addFavorite"))

                Text(record.timestamp, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(AppTheme.Spacing.regular)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                .stroke(Color(.separator).opacity(0.28), lineWidth: 1)
        }
    }
}

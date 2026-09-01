import SwiftUI

struct InputFieldView: View {
    let label: String
    @Binding var text: String
    let unit: String
    var placeholder: String = "0"
    var isDisabled: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            HStack(spacing: AppTheme.Spacing.regular) {
                TextField(placeholder, text: $text)
                    .keyboardType(.decimalPad)
                    .font(.body.weight(.semibold))
                    .disabled(isDisabled)
                    .opacity(isDisabled ? 0.5 : 1.0)
                    .accessibilityLabel(label)
                    .accessibilityValue(text.isEmpty ? String(localized: "accessibility.empty") : "\(text) \(unit)")
                Text(unit)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 38, alignment: .trailing)
            }
            .padding(.horizontal, AppTheme.Spacing.regular)
            .frame(minHeight: 52)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                    .stroke(Color(.separator).opacity(0.32), lineWidth: 1)
            }
        }
    }
}

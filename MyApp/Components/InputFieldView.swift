import SwiftUI

struct InputFieldView: View {
    let label: String
    @Binding var text: String
    let unit: String
    var placeholder: String = "0"
    var isDisabled: Bool = false
    var isValueAllowed: Bool = true

    @Environment(\.analyticsTool) private var analyticsTool

    private var isInvalid: Bool {
        !isDisabled && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (!isValueAllowed || Double(localizedInput: text) == nil)
    }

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
                    .stroke(isInvalid ? Color.red : Color(.separator).opacity(0.32), lineWidth: isInvalid ? 1.5 : 1)
            }
            if isInvalid {
                Label(String(localized: "field.invalidNumber"), systemImage: "exclamationmark.circle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.red)
            }
        }
        // Yalnız geçersiz duruma geçişte; alan adı ve girilen değer gönderilmez.
        .onChange(of: isInvalid) { _, invalid in
            guard invalid else { return }
            Analytics.capture("validation_error", [
                "tool": analyticsTool,
                "reason": Double(localizedInput: text) == nil ? "not_a_number" : "out_of_range"
            ])
        }
    }
}

/// Güç + birim (kW/kVA/MW/MVA) + gerekirse cosφ — güçten akım hesabı yapan ekranlarda ortak
struct PowerInputFields: View {
    @Binding var powerText: String
    @Binding var powerUnit: PowerInputUnit
    @Binding var powerFactorText: String
    /// Ekran cosφ'yi ayrıca gösteriyorsa (ör. kablo kesitinde gerilim düşümü için) false
    var showsPowerFactor: Bool = true

    var body: some View {
        VStack(spacing: AppTheme.Spacing.large) {
            UnitPickerView(
                title: String(localized: "power.inputUnit"),
                selection: $powerUnit,
                labelProvider: { $0.title }
            )
            InputFieldView(
                label: String(localized: powerUnit.isActivePower ? "power.active" : "power.apparent"),
                text: $powerText,
                unit: powerUnit.title
            )
            if showsPowerFactor && powerUnit.isActivePower {
                InputFieldView(label: "cosφ", text: $powerFactorText, unit: "", placeholder: "0,85")
            }
        }
    }
}

/// Serbest metin alanı (proje adı, firma vb.); `InputFieldView` ile aynı görünüm.
struct TextInputFieldView: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.medium) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .font(.body.weight(.semibold))
                .textInputAutocapitalization(.words)
                .accessibilityLabel(label)
                .padding(.horizontal, AppTheme.Spacing.regular)
                .frame(minHeight: 52)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.CornerRadius.medium)
                        .stroke(Color(.separator).opacity(0.32), lineWidth: 1)
                }
        }
    }
}

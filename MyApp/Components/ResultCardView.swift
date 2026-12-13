import SwiftUI
import UIKit

struct ResultCardView: View {
    let title: String
    let value: String
    let unit: String
    let formula: String
    /// Kopyala/paylaş için değer; kart kısa gösterirken geçmiş hassasiyeti korunur (ELC-124). Nil ise `value`.
    var exportValue: String? = nil

    @State private var didCopy = false
    @State private var copyFeedbackTrigger = 0

    var exportText: String {
        "\(title): \(exportValue ?? value) \(unit)\n\(formula)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.regular) {
            HStack {
                Label(title, systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(AppTheme.Brand.electricBlue)
                Spacer()
                Text(unit)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
            Divider()
            HStack(spacing: AppTheme.Spacing.medium) {
                Image(systemName: "function")
                    .foregroundStyle(AppTheme.Brand.amber)
                Text(formula)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: AppTheme.Spacing.regular) {
                Button {
                    UIPasteboard.general.string = exportText
                    didCopy = true
                    copyFeedbackTrigger += 1
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        didCopy = false
                    }
                } label: {
                    Label(
                        String(localized: didCopy ? "action.copied" : "action.copy"),
                        systemImage: didCopy ? "checkmark" : "doc.on.doc"
                    )
                }

                ShareLink(item: exportText) {
                    Label(String(localized: "action.share"), systemImage: "square.and.arrow.up")
                }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
        }
        .padding(AppTheme.Spacing.large)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large))
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.CornerRadius.large)
                .stroke(AppTheme.Brand.electricBlue.opacity(0.24), lineWidth: 1)
        }
        .transition(.scale(scale: 0.9).combined(with: .opacity))
        .sensoryFeedback(.success, trigger: copyFeedbackTrigger)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value) \(unit)")
        .accessibilityHint(formula)
    }
}

/// Hesaplayıcı ekranlarının altında gösterilen standart/varsayım notu.
/// Riskli hesaplarda (kablo, kısa devre, kesici, trafo...) hangi kabullerle
/// çalışıldığını görünür kılar — sonuçlar mühendislik kontrolünün yerine geçmez.
struct AssumptionNoteView: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: AppTheme.Spacing.medium) {
            Image(systemName: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, AppTheme.Spacing.small)
        .accessibilityElement(children: .combine)
    }
}

import Foundation

extension Double {
    /// Tek nokta veya virgül ondalık kabul edilir. Gruplama varsa ayırıcılar
    /// tutarlı olmalı ve ilk gruptan sonraki her grup üç basamak içermelidir.
    init?(localizedInput text: String) {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
        let exponentStart = input.firstIndex { $0 == "e" || $0 == "E" } ?? input.endIndex
        let mantissa = input[..<exponentStart]
        let exponent = input[exponentStart...]
        let punctuation = mantissa.filter { $0 == "." || $0 == "," }
        let decimalIndex = punctuation.count == 1 || Set(punctuation).count == 2
            ? mantissa.lastIndex { $0 == "." || $0 == "," }
            : nil

        let integerPart = String(mantissa[..<(decimalIndex ?? mantissa.endIndex)])
        let integer: String
        if integerPart.range(of: #"^[+-]?[0-9]*$"#, options: .regularExpression) != nil {
            integer = integerPart
        } else {
            guard integerPart.range(
                of: #"^[+-]?[0-9]{1,3}([., '])[0-9]{3}(?:\1[0-9]{3})*$"#,
                options: .regularExpression
            ) != nil else { return nil }
            integer = integerPart.filter { $0 != "." && $0 != "," && $0 != " " && $0 != "'" }
        }

        let fraction = decimalIndex.map { "." + mantissa[mantissa.index(after: $0)...] } ?? ""
        guard fraction.dropFirst().utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Double(integer + fraction + exponent), value.isFinite else { return nil }
        self = value
    }

    var formatted2: String {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 4
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    /// Sonuç satırları için en fazla `digits` ondalık (ör. akım 37,36 A).
    func formatted(maxFractionDigits digits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    /// kA sonuçları: 10 kA ve üstü bir, altı iki ondalık (23,7 kA · 2,37 kA).
    var formattedKA: String { formatted(maxFractionDigits: abs(self) >= 10 ? 1 : 2) }

    var formattedEngineering: String {
        if self >= 1_000_000 {
            return "\((self / 1_000_000).formatted2) M"
        } else if self >= 1_000 {
            return "\((self / 1_000).formatted2) k"
        } else if self < 0.001 && self > 0 {
            return "\((self * 1_000).formatted2) m"
        }
        return formatted2
    }

    /// Formats a value expressed in percentage points using the active locale.
    /// For example, `1.351` becomes `%1,351` in Turkish and `1,351 %` in German.
    func formattedPercent(locale: Locale = .current, maxFractionDigits: Int = 4) -> String {
        (self / 100).formatted(
            .percent
                .locale(locale)
                .precision(.fractionLength(0...maxFractionDigits))
        )
    }
}

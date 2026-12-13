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
    /// Sıfırdan farklı değer hiçbir zaman "0" basılmaz: gerekirse ondalık artar (3 A → 0,003 kA).
    func formatted(maxFractionDigits digits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = Double.fractionDigits(preserving: self, self, from: digits)
        formatter.roundingMode = .halfEven
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    /// kA sonuçları: 10 kA ve üstü bir, altı iki ondalık (23,7 kA · 2,37 kA).
    var formattedKA: String { formatted(maxFractionDigits: Double.kADigits(self)) }

    /// `base`'den başlayıp iki değerin sırası (<, =, >) ve sıfır olmayan değerlerin sıfırdan farkı
    /// yuvarlamadan sonra da korunana kadar ondalık sayısını artırır (en çok `limit`).
    /// Karar veren karşılaştırmalar ekranda kararla çelişmesin diye (ELC-117).
    static func fractionDigits(preserving a: Double, _ b: Double, from base: Int, limit: Int = 6) -> Int {
        func round(_ x: Double, _ d: Int) -> Double {
            let scale = pow(10, Double(d))
            return (x * scale).rounded(.toNearestOrEven) / scale
        }
        guard base < limit, a.isFinite, b.isFinite else { return max(base, 0) }
        for digits in base...limit {
            let ra = round(a, digits), rb = round(b, digits)
            let orderKept = (a < b) == (ra < rb) && (a > b) == (ra > rb)
            let nonZeroKept = (a == 0 || ra != 0) && (b == 0 || rb != 0)
            if orderKept && nonZeroKept { return digits }
        }
        return limit
    }

    static func kADigits(_ values: Double...) -> Int { values.allSatisfy { abs($0) >= 10 } ? 1 : 2 }

    /// Karşılaştırılan iki sonuç aynı ondalıkla, sıraları korunarak.
    static func formattedPair(_ a: Double, _ b: Double, maxFractionDigits base: Int) -> (String, String) {
        let digits = fractionDigits(preserving: a, b, from: base)
        return (a.formatted(maxFractionDigits: digits), b.formatted(maxFractionDigits: digits))
    }

    /// kA çifti: ikisi de ≥ 10 kA ise bir, değilse iki ondalıktan başlar.
    static func formattedKAPair(_ a: Double, _ b: Double) -> (String, String) {
        formattedPair(a, b, maxFractionDigits: kADigits(a, b))
    }

    /// Yüzde çifti (ör. düşüm ve sınırı): sıra korunarak, iki ondalıktan başlar.
    static func formattedPercentPair(_ a: Double, _ b: Double, locale: Locale = .current) -> (String, String) {
        let digits = fractionDigits(preserving: a, b, from: 2)
        return (a.formattedPercent(locale: locale, maxFractionDigits: digits),
                b.formattedPercent(locale: locale, maxFractionDigits: digits))
    }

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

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

    /// `digits` ondalığa kadar düz ondalık metin (yuvarlama NumberFormatter'ın kendi kuralıyla).
    func decimalString(maxFractionDigits digits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    /// Sonuç satırları için en fazla `digits` ondalık (ör. akım 37,36 A).
    /// Sıfırdan farklı değer hiçbir zaman "0" basılmaz: gerekirse ondalık artar (3 A → 0,003 kA).
    func formatted(maxFractionDigits digits: Int) -> String {
        decimalString(maxFractionDigits: Double.fractionDigits(preserving: self, self, from: digits))
    }

    /// kA sonuçları: 10 kA ve üstü bir, altı iki ondalık (23,7 kA · 2,37 kA).
    var formattedKA: String { formatted(maxFractionDigits: Double.kADigits(self)) }

    /// Ondalık sayısı, son biçimlenmiş metinlere bakılarak seçilir (ELC-117/123):
    /// `base`'den başlayıp farklı iki değer farklı, sıfırdan farklı değer "0"dan farklı görünene kadar artar.
    /// Yuvarlama monoton olduğundan metinler farklıysa sıra da korunur.
    static let fractionDigitLimit = 15

    static func fractionDigits(_ a: Double, _ b: Double, from base: Int,
                               format: (Double, Int) -> String) -> Int {
        guard a.isFinite, b.isFinite else { return max(base, 0) }
        let start = max(base, 0)
        guard start < fractionDigitLimit else { return start }
        for digits in start...fractionDigitLimit {
            let zero = format(0, digits)
            let ta = format(a, digits), tb = format(b, digits)
            let distinct = a == b || ta != tb
            let nonZero = (a == 0 || ta != zero) && (b == 0 || tb != zero)
            if distinct && nonZero { return digits }
        }
        return fractionDigitLimit
    }

    static func fractionDigits(preserving a: Double, _ b: Double, from base: Int) -> Int {
        fractionDigits(a, b, from: base) { $0.decimalString(maxFractionDigits: $1) }
    }

    static func kADigits(_ values: Double...) -> Int { values.allSatisfy { abs($0) >= 10 } ? 1 : 2 }

    /// Karşılaştırılan iki sonuç aynı ondalıkla, sıraları korunarak.
    static func formattedPair(_ a: Double, _ b: Double, maxFractionDigits base: Int) -> (String, String) {
        let digits = fractionDigits(preserving: a, b, from: base)
        return (a.decimalString(maxFractionDigits: digits), b.decimalString(maxFractionDigits: digits))
    }

    /// kA çifti: ikisi de ≥ 10 kA ise bir, değilse iki ondalıktan başlar.
    static func formattedKAPair(_ a: Double, _ b: Double) -> (String, String) {
        formattedPair(a, b, maxFractionDigits: kADigits(a, b))
    }

    /// Kullanıcı girdisi en az eski hassasiyetiyle (4 ondalık), karşılaştırma daha fazlasını gerektiriyorsa onunla (ELC-132).
    static func inputDigits(_ digits: Int) -> Int { max(4, digits) }

    /// Yüzde çifti, hesaplanan sonuç ve girilen sınır (ör. düşüm ve sınırı): sonuç iki ondalıktan başlar,
    /// sınır en az 4 ondalık; seçilen hassasiyet iki tarafa da uygulanır.
    static func formattedPercentPair(_ result: Double, limit: Double, locale: Locale = .current) -> (String, String) {
        let digits = fractionDigits(result, limit, from: 2) { $0.formattedPercent(locale: locale, maxFractionDigits: $1) }
        return (result.formattedPercent(locale: locale, maxFractionDigits: digits),
                limit.formattedPercent(locale: locale, maxFractionDigits: inputDigits(digits)))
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

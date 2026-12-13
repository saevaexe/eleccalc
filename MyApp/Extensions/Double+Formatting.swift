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

    /// Kullanıcı girdisi girildiği gibi: 15 anlamlı basamak (ikili kayan nokta gürültüsü görünmez,
    /// 39,99999 · 25,00001 · 0,1 olduğu gibi). ELC-138.
    var inputText: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesSignificantDigits = true
        formatter.minimumSignificantDigits = 1
        formatter.maximumSignificantDigits = 15
        return formatter.string(from: NSNumber(value: self)) ?? "\(self)"
    }

    /// Sonuç satırları için en fazla `digits` ondalık (ör. akım 37,36 A).
    /// Sıfırdan farklı değer hiçbir zaman "0" basılmaz: gerekirse ondalık artar (3 A → 0,003 kA).
    func formatted(maxFractionDigits digits: Int) -> String {
        decimalString(maxFractionDigits: Double.resultDigits([.results(self, self)], from: digits))
    }

    /// kA sonuçları: 10 kA ve üstü bir, altı iki ondalık (23,7 kA · 2,37 kA).
    var formattedKA: String { formatted(maxFractionDigits: Double.kADigits(self)) }

    static func kADigits(_ values: Double...) -> Int { values.allSatisfy { abs($0) >= 10 } ? 1 : 2 }

    // MARK: - Karşılaştırılan değerler (ELC-117/123/132/138)

    /// Bir kontrolün karşılaştırdığı iki değer. Girdi `inputText` ile tam, hesaplanan sonuç seçilen ondalıkla basılır.
    enum ComparedPair {
        case results(Double, Double)           // ikisi de hesaplanan
        case resultAndInput(Double, Double)    // sonuç, girdi
    }

    static let fractionDigitLimit = 15

    /// Hesaplanan değerlerin ortak ondalık sayısı: `base`'den başlar, tüm çiftlerin basılmış metinleri
    /// geri okunduğunda gerçek ilişkiyi (<, =, >) gösterene ve sıfır olmayan değer 0 görünmeyene kadar artar.
    static func resultDigits(_ pairs: [ComparedPair], from base: Int,
                             format: (Double, Int) -> String = { $0.decimalString(maxFractionDigits: $1) },
                             input: (Double) -> String = { $0.inputText },
                             parse: (String) -> Double? = Double.parseDecimal) -> Int {
        let start = max(base, 0)
        guard start < fractionDigitLimit else { return start }
        for digits in start...fractionDigitLimit {
            let ok = pairs.allSatisfy { pair in
                let (a, b, ta, tb): (Double, Double, String, String)
                switch pair {
                case let .results(x, y):        (a, b, ta, tb) = (x, y, format(x, digits), format(y, digits))
                case let .resultAndInput(x, y): (a, b, ta, tb) = (x, y, format(x, digits), input(y))
                }
                guard a.isFinite, b.isFinite else { return true }
                guard let va = parse(ta), let vb = parse(tb) else { return false }
                let relationKept = (a < b) == (va < vb) && (a > b) == (va > vb)
                let nonZero = (a == 0 || va != 0) && (b == 0 || vb != 0)
                return relationKept && nonZero
            }
            if ok { return digits }
        }
        return fractionDigitLimit
    }

    static func parseDecimal(_ text: String) -> Double? {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.number(from: text)?.doubleValue
    }

    /// İki hesaplanan sonuç aynı ondalıkla, ilişkileri korunarak.
    static func formattedPair(_ a: Double, _ b: Double, maxFractionDigits base: Int) -> (String, String) {
        let digits = resultDigits([.results(a, b)], from: base)
        return (a.decimalString(maxFractionDigits: digits), b.decimalString(maxFractionDigits: digits))
    }

    /// kA çifti: ikisi de ≥ 10 kA ise bir, değilse iki ondalıktan başlar.
    static func formattedKAPair(_ a: Double, _ b: Double) -> (String, String) {
        formattedPair(a, b, maxFractionDigits: kADigits(a, b))
    }

    /// Yüzde: hesaplanan sonuç (iki ondalıktan başlar) ve girilen sınır (tam), ilişki korunarak.
    static func formattedPercentPair(_ result: Double, limit: Double, locale: Locale = .current) -> (String, String) {
        func percent(_ value: Double, _ digits: Int) -> String {
            value.formattedPercent(locale: locale, maxFractionDigits: digits)
        }
        func parse(_ text: String) -> Double? {
            (try? Double(text, format: .percent.locale(locale))).map { $0 * 100 }
        }
        // Girdi tam: anlamlı basamakla (0,041 × 100 gibi ikili gürültü görünmez)
        let limitText = (limit / 100).formatted(.percent.locale(locale).precision(.significantDigits(1...15)))
        let digits = resultDigits([.resultAndInput(result, limit)], from: 2, format: percent,
                                  input: { _ in limitText }, parse: parse)
        return (percent(result, digits), limitText)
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

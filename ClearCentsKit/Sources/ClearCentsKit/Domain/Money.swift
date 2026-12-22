import Foundation

/// Integer minor units. `1234` is $12.34 in a two-decimal currency.
///
/// Money is never a `Double`. Text is parsed digit by digit into cents and all
/// arithmetic stays in integers, so a cent can never be lost to rounding.
public typealias Cents = Int

public enum Money {
    public static let defaultCurrencyCode = "CAD"
    public static let defaultLocaleIdentifier = "en_CA"

    /// Largest amount accepted from user input: 999,999,999.99.
    public static let maxAmountCents: Cents = 99_999_999_999

    /// Exact sum. Traps on overflow rather than wrapping silently.
    public static func sum<S: Sequence>(_ values: S) -> Cents where S.Element == Cents {
        values.reduce(0, +)
    }

    /// Plain decimal with no symbol or grouping, for CSV export and text fields: `1234.56`.
    public static func decimalString(_ cents: Cents) -> String {
        let sign = cents < 0 ? "-" : ""
        let magnitude = cents.magnitude
        let whole = magnitude / 100
        let fraction = magnitude % 100
        return "\(sign)\(whole).\(fraction < 10 ? "0" : "")\(fraction)"
    }

    /// Display string, e.g. `format(123_456)` → `$1,234.56`.
    ///
    /// - Parameter signed: show a leading `+` on positive values (income, deltas).
    public static func format(
        _ cents: Cents,
        currencyCode: String = defaultCurrencyCode,
        locale: Locale = Locale(identifier: defaultLocaleIdentifier),
        signed: Bool = false
    ) -> String {
        let amount = Decimal(cents) / Decimal(100)
        var style = Decimal.FormatStyle.Currency(code: currencyCode, locale: locale)
            .presentation(.narrow)
        if signed {
            style = style.sign(strategy: .always(showZero: false))
        }
        return amount.formatted(style)
    }

    /// Currencies whose minor unit is not two digits (ISO 4217). The app
    /// stores two-decimal minor units, so these are refused rather than
    /// silently mis-scaled until storage supports them.
    static let nonTwoDecimalCurrencies: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "UYI", "VND", "VUV", "XAF",
        "XOF", "XPF", "BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND", "CLF", "UYW",
    ]

    /// A three-letter ISO code that this version can store correctly.
    public static func isSupportedCurrency(_ code: String) -> Bool {
        guard code.count == 3, code.allSatisfy({ $0.isASCII && $0.isUppercase }) else { return false }
        let known = Locale.Currency.isoCurrencies.contains { $0.identifier == code }
        return known && !nonTwoDecimalCurrencies.contains(code)
    }
}

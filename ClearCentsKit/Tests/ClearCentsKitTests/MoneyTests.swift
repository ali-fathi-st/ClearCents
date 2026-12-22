import Foundation
import Testing
@testable import ClearCentsKit

@Suite("Amount parsing")
struct AmountParserTests {
    @Test("reads plain amounts", arguments: [
        ("65", 6_500), ("6.5", 650), ("6.50", 650), ("85.40", 8_540), ("125.40", 12_540), ("18.99", 1_899),
        ("2400", 240_000), (".99", 99), ("0.05", 5), ("5.", 500), ("007", 700), ("$85.40", 8_540),
        ("85.40$", 8_540), ("CAD 85.40", 8_540), ("  65  ", 6_500),
    ])
    func readsPlainAmounts(input: String, expected: Int) {
        #expect(AmountParser.parse(input) == .success(expected))
    }

    @Test("handles thousands and decimal separators", arguments: [
        ("1,250", 125_000), ("1,250.40", 125_040), ("1,250,000", 125_000_000), ("$2,400.00", 240_000),
        ("1 250,40", 125_040), ("1.250,40", 125_040), ("85,40", 8_540), ("85,4", 8_540), ("1'250.40", 125_040),
    ])
    func handlesSeparators(input: String, expected: Int) {
        #expect(AmountParser.parse(input) == .success(expected))
    }

    @Test("never loses a cent to floating point")
    func exactCents() {
        // 1.15 * 100 is 114.99999999999999 in IEEE 754.
        #expect(AmountParser.cents(from: "1.15") == 115)
        #expect(AmountParser.cents(from: "0.29") == 29)
        #expect(AmountParser.cents(from: "4.35") == 435)
        #expect(AmountParser.cents(from: "1001.10") == 100_110)
        #expect(AmountParser.cents(from: "999999999.99") == 99_999_999_999)
    }

    @Test("rejects instead of guessing", arguments: [
        ("", AmountParseFailure.empty), ("   ", .empty), ("abc", .notANumber), ("$", .notANumber),
        (".", .notANumber), ("12abc", .notANumber), ("6.505", .tooManyDecimals),
        ("1,250.405", .tooManyDecimals), ("1.2.3", .ambiguousSeparator), ("1,25,0", .ambiguousSeparator),
        (",250", .ambiguousSeparator), ("12,34.56", .ambiguousSeparator), ("-5", .negative),
        ("(5.00)", .negative), ("5-", .negative), ("1000000000", .tooLarge),
    ])
    func rejects(input: String, reason: AmountParseFailure) {
        #expect(AmountParser.parse(input) == .failure(reason))
    }
}

@Suite("Money")
struct MoneyTests {
    @Test("formats CAD for en-CA by default")
    func formatsCAD() {
        #expect(Money.format(123_456) == "$1,234.56")
        #expect(Money.format(5) == "$0.05")
        #expect(Money.format(0) == "$0.00")
    }

    @Test("formats negatives and signed values")
    func formatsSigns() {
        #expect(Money.format(-8_540) == "-$85.40")
        #expect(Money.format(240_000, signed: true) == "+$2,400.00")
        #expect(Money.format(0, signed: true) == "$0.00")
    }

    @Test("respects currency and locale")
    func formatsOtherCurrencies() {
        #expect(Money.format(123_456, currencyCode: "USD", locale: Locale(identifier: "en_US")) == "$1,234.56")
        #expect(Money.format(123_456, currencyCode: "EUR", locale: Locale(identifier: "en_CA")) == "€1,234.56")
    }

    @Test("sums exactly")
    func sums() {
        #expect(Money.sum([10, 20, 30]) == 60)
        #expect(Money.sum([Cents]()) == 0)
    }

    @Test("writes plain decimals for export")
    func decimalStrings() {
        #expect(Money.decimalString(123_456) == "1234.56")
        #expect(Money.decimalString(5) == "0.05")
        #expect(Money.decimalString(-650) == "-6.50")
        #expect(Money.decimalString(0) == "0.00")
    }

    @Test("supports two-decimal currencies only")
    func supportedCurrencies() {
        #expect(Money.isSupportedCurrency("CAD"))
        #expect(Money.isSupportedCurrency("USD"))
        #expect(Money.isSupportedCurrency("EUR"))
        #expect(!Money.isSupportedCurrency("JPY"))
        #expect(!Money.isSupportedCurrency("KWD"))
        #expect(!Money.isSupportedCurrency("cad"))
        #expect(!Money.isSupportedCurrency("DOLLARS"))
        #expect(!Money.isSupportedCurrency("ZZZ"))
    }
}

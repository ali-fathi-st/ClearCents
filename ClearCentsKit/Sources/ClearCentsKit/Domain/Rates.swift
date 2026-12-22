import Foundation

/// Annual interest rate in parts per million: 19.99% APR is `199_900`, 6.875% is `68_750`.
/// Three decimal places of a percent stay exact without floating point.
public typealias RatePPM = Int

public enum Rates {
    public static let ppmPerPercent = 10_000
    /// 1000%: rejects typos while still allowing payday-loan style rates.
    public static let maxAPRPPM: RatePPM = 10_000_000

    public static func isValid(_ ppm: RatePPM) -> Bool {
        ppm >= 0 && ppm <= maxAPRPPM
    }

    /// Parses `"19.99"`, `"19.99%"` or `"6,875"`. Returns nil for anything else.
    public static func parsePercent(_ input: String) -> RatePPM? {
        var text = input.trimmingCharacters(in: .whitespaces)
        if text.hasSuffix("%") { text.removeLast() }
        text = text.trimmingCharacters(in: .whitespaces)
        if let comma = text.firstIndex(of: ",") { text.replaceSubrange(comma...comma, with: ".") }

        let parts = text.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        let whole = parts[0]
        let fraction = parts.count == 2 ? parts[1] : ""
        guard (1...4).contains(whole.count), whole.allSatisfy(AmountParser.isDigit) else { return nil }
        if parts.count == 2 {
            guard (1...3).contains(fraction.count), fraction.allSatisfy(AmountParser.isDigit) else { return nil }
        }
        let paddedFraction = fraction + String(repeating: "0", count: 3 - fraction.count)
        guard let wholeValue = Int(whole), let fractionValue = Int(paddedFraction) else { return nil }

        let ppm = wholeValue * ppmPerPercent + fractionValue * 10
        return isValid(ppm) ? ppm : nil
    }

    /// `199_900` → `"19.99"`, `68_750` → `"6.875"`, `50_000` → `"5"`.
    public static func percentString(_ ppm: RatePPM, minimumDecimals: Int = 0) -> String {
        precondition(isValid(ppm), "Invalid rate: \(ppm)")
        let whole = ppm / ppmPerPercent
        let thousandths = (ppm % ppmPerPercent) / 10
        var fraction = String(thousandths)
        fraction = String(repeating: "0", count: 3 - fraction.count) + fraction
        while fraction.hasSuffix("0") { fraction.removeLast() }
        while fraction.count < minimumDecimals { fraction.append("0") }
        return fraction.isEmpty ? String(whole) : "\(whole).\(fraction)"
    }

    /// One month of interest at APR ÷ 12, rounded half-up to the cent.
    ///
    /// This is the display estimate on debt cards. Creditors may compound
    /// daily, so the UI must label it as an estimate.
    public static func estimatedMonthlyInterest(balance: Cents, apr: RatePPM) -> Cents {
        precondition(isValid(apr), "Invalid rate: \(apr)")
        guard balance > 0, apr > 0 else { return 0 }
        let divisor = 12 * 1_000_000
        return (balance * apr + divisor / 2) / divisor
    }

    /// The rate in force on a given day: the promotional rate up to and
    /// including its expiry date, the regular APR afterwards.
    public static func effectiveAPR(
        regular: RatePPM,
        promotional: RatePPM?,
        promotionExpiresOn: LocalDate?,
        on day: LocalDate
    ) -> RatePPM {
        if let promotional, let promotionExpiresOn, day <= promotionExpiresOn {
            return promotional
        }
        return regular
    }
}

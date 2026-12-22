import Foundation

public enum AmountParseFailure: String, Error, Sendable, CaseIterable {
    case empty
    case notANumber
    case tooManyDecimals
    case ambiguousSeparator
    case negative
    case tooLarge
}

/// Turns a human-typed amount into cents without ever using floating point.
///
/// Accepted: `65`, `6.5`, `6.50`, `$1,250.40`, `1 250,40`, `85,40`, `.99`, `CAD 85.40`
/// Rejected, never guessed: `6.505` (too many decimals), `1,25,0`, `-5`, `abc`.
///
/// Separator rules, in order:
/// - Both `.` and `,` present: the right-most one is the decimal separator.
/// - Only `,`: a single comma followed by exactly three digits is a thousands
///   separator (`1,250`); followed by one or two digits it is a decimal comma (`85,40`).
/// - Only `.`: decimal separator; more than one is rejected.
public enum AmountParser {
    public static func parse(_ input: String) -> Result<Cents, AmountParseFailure> {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .failure(.empty) }

        if let first = trimmed.first, first == "-" || first == "−" || first == "(" {
            return .failure(.negative)
        }
        if trimmed.hasSuffix("-") { return .failure(.negative) }

        let text = removingCurrencyAndSpacing(trimmed)
        guard !text.isEmpty,
              text.allSatisfy({ isDigit($0) || $0 == "." || $0 == "," }),
              text.contains(where: isDigit)
        else { return .failure(.notANumber) }

        let dots = text.filter { $0 == "." }.count
        let commas = text.filter { $0 == "," }.count
        var whole: String
        var fraction = ""

        if dots > 0 && commas > 0 {
            let lastDot = text.lastIndex(of: ".")!
            let lastComma = text.lastIndex(of: ",")!
            let decimalSeparator: Character = lastDot > lastComma ? "." : ","
            let groupSeparator: Character = decimalSeparator == "." ? "," : "."
            if text.filter({ $0 == decimalSeparator }).count > 1 { return .failure(.ambiguousSeparator) }
            let parts = split(text, atLast: decimalSeparator)
            if !isValidGrouping(parts.0, separator: groupSeparator) { return .failure(.ambiguousSeparator) }
            whole = parts.0.filter { $0 != groupSeparator }
            fraction = parts.1
        } else if commas > 0 {
            let parts = split(text, atLast: ",")
            if commas == 1 && parts.1.count != 3 {
                whole = parts.0
                fraction = parts.1
            } else if isValidGrouping(text, separator: ",") {
                whole = text.filter { $0 != "," }
            } else {
                return .failure(.ambiguousSeparator)
            }
        } else if dots > 1 {
            return .failure(.ambiguousSeparator)
        } else if dots == 1 {
            let parts = split(text, atLast: ".")
            whole = parts.0
            fraction = parts.1
        } else {
            whole = text
        }

        if whole.isEmpty && fraction.isEmpty { return .failure(.notANumber) }
        if fraction.count > 2 { return .failure(.tooManyDecimals) }

        var wholeDigits = String(whole.drop(while: { $0 == "0" }))
        if wholeDigits.isEmpty { wholeDigits = "0" }
        if wholeDigits.count > 9 { return .failure(.tooLarge) }

        let paddedFraction = fraction + String(repeating: "0", count: 2 - fraction.count)
        guard let wholeValue = Int(wholeDigits), let fractionValue = Int(paddedFraction) else {
            return .failure(.notANumber)
        }
        let cents = wholeValue * 100 + fractionValue
        if cents > Money.maxAmountCents { return .failure(.tooLarge) }
        return .success(cents)
    }

    /// Convenience for call sites that only need the value.
    public static func cents(from input: String) -> Cents? {
        if case .success(let cents) = parse(input) { return cents }
        return nil
    }

    // MARK: - Helpers

    static func isDigit(_ character: Character) -> Bool {
        guard let ascii = character.asciiValue else { return false }
        return ascii >= 48 && ascii <= 57
    }

    private static func isASCIILetter(_ character: Character) -> Bool {
        guard let ascii = character.asciiValue else { return false }
        return (ascii >= 65 && ascii <= 90) || (ascii >= 97 && ascii <= 122)
    }

    /// Drops currency symbols, standalone three-letter codes (`CAD`), spaces
    /// (including non-breaking ones) and apostrophe group separators.
    private static func removingCurrencyAndSpacing(_ text: String) -> String {
        let symbols: Set<Character> = ["$", "€", "£", "¥", "'", "’"]
        let characters = Array(text)
        var result = ""
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if isASCIILetter(character) {
                var end = index
                while end < characters.count && isASCIILetter(characters[end]) { end += 1 }
                let before: Character? = index > 0 ? characters[index - 1] : nil
                let after: Character? = end < characters.count ? characters[end] : nil
                let boundedBefore = before.map { !isDigit($0) && !isASCIILetter($0) } ?? true
                let boundedAfter = after.map { !isDigit($0) && !isASCIILetter($0) } ?? true
                if end - index == 3 && boundedBefore && boundedAfter {
                    index = end // a currency code such as CAD or USD
                    continue
                }
                result.append(contentsOf: characters[index..<end])
                index = end
                continue
            }
            if !symbols.contains(character) && !character.isWhitespace {
                result.append(character)
            }
            index += 1
        }
        return result
    }

    private static func split(_ text: String, atLast separator: Character) -> (String, String) {
        guard let index = text.lastIndex(of: separator) else { return (text, "") }
        return (String(text[..<index]), String(text[text.index(after: index)...]))
    }

    /// `1,250,000` is valid grouping; `1,25,0` and `,250` are not.
    private static func isValidGrouping(_ text: String, separator: Character) -> Bool {
        let groups = text.split(separator: separator, omittingEmptySubsequences: false)
        guard let first = groups.first, (1...3).contains(first.count), first.allSatisfy(isDigit) else {
            return false
        }
        return groups.dropFirst().allSatisfy { $0.count == 3 && $0.allSatisfy(isDigit) }
    }
}

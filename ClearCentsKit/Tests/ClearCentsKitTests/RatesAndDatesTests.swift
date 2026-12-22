import Foundation
import Testing
@testable import ClearCentsKit

private func date(_ text: String) -> LocalDate {
    guard let value = LocalDate(text) else { fatalError("Bad test date \(text)") }
    return value
}

@Suite("Rates")
struct RatesTests {
    @Test("parses percentages", arguments: [
        ("19.99", 199_900), ("19.99%", 199_900), ("20.99 %", 209_900), ("6.875", 68_750),
        ("6,2", 62_000), ("0", 0), ("5", 50_000),
    ])
    func parses(input: String, ppm: Int) {
        #expect(Rates.parsePercent(input) == ppm)
    }

    @Test("rejects malformed percentages", arguments: ["", "abc", "-1", "19.9999", "1001", "1.2.3", "5."])
    func rejects(input: String) {
        #expect(Rates.parsePercent(input) == nil)
    }

    @Test("round-trips to a display string")
    func displayStrings() {
        #expect(Rates.percentString(199_900) == "19.99")
        #expect(Rates.percentString(68_750) == "6.875")
        #expect(Rates.percentString(50_000) == "5")
        #expect(Rates.percentString(50_000, minimumDecimals: 2) == "5.00")
        #expect(Rates.percentString(62_000, minimumDecimals: 2) == "6.20")
    }

    @Test("estimates one month of interest to the cent")
    func monthlyInterest() {
        // $4,200.00 at 20.99% → 4200 × 0.2099 / 12 = $73.465 → $73.47
        #expect(Rates.estimatedMonthlyInterest(balance: 420_000, apr: 209_900) == 7_347)
        // $11,800.00 at 6.2% → $60.9666… → $60.97
        #expect(Rates.estimatedMonthlyInterest(balance: 1_180_000, apr: 62_000) == 6_097)
        #expect(Rates.estimatedMonthlyInterest(balance: 0, apr: 209_900) == 0)
        #expect(Rates.estimatedMonthlyInterest(balance: 420_000, apr: 0) == 0)
    }

    @Test("applies a promotional rate through its expiry date, then the regular rate")
    func promotionalRate() {
        let expiry = date("2027-03-31")
        func rate(on day: String) -> RatePPM {
            Rates.effectiveAPR(regular: 94_500, promotional: 39_900, promotionExpiresOn: expiry, on: date(day))
        }
        #expect(rate(on: "2027-03-30") == 39_900)
        #expect(rate(on: "2027-03-31") == 39_900)
        #expect(rate(on: "2027-04-01") == 94_500)
        #expect(Rates.effectiveAPR(regular: 94_500, promotional: nil, promotionExpiresOn: nil, on: date("2027-01-01")) == 94_500)
    }
}

@Suite("Local dates")
struct LocalDateTests {
    @Test("accepts real calendar days only")
    func validation() {
        #expect(LocalDate("2026-11-14") != nil)
        #expect(LocalDate("2028-02-29") != nil)
        #expect(LocalDate("2026-02-29") == nil)
        #expect(LocalDate("2026-13-01") == nil)
        #expect(LocalDate("2026-1-5") == nil)
        #expect(LocalDate("14/11/2026") == nil)
        #expect(LocalDate("2026-11-14")?.description == "2026-11-14")
    }

    @Test("adds days across month, year and daylight-saving boundaries")
    func addingDays() {
        #expect(date("2026-11-14").adding(days: 29) == date("2026-12-13"))
        #expect(date("2026-12-31").adding(days: 1) == date("2027-01-01"))
        #expect(date("2026-03-01").adding(days: -1) == date("2026-02-28"))
        // Clocks change on 2026-03-08 and 2026-11-01 in Edmonton; a day is still a day.
        #expect(date("2026-03-07").adding(days: 2) == date("2026-03-09"))
        #expect(date("2026-10-31").adding(days: 2) == date("2026-11-02"))
        #expect(date("2026-03-07").days(until: date("2026-03-09")) == 2)
        #expect(date("2026-11-14").days(until: date("2026-12-13")) == 29)
        #expect(date("2026-12-13").days(until: date("2026-11-14")) == -29)
        #expect(date("1970-01-01").epochDay == 0)
        #expect(LocalDate(epochDay: 0) == date("1970-01-01"))
    }

    @Test("adds months, clamping to month end and returning to the anchor day")
    func addingMonths() {
        #expect(date("2026-01-31").adding(months: 1) == date("2026-02-28"))
        #expect(date("2028-01-31").adding(months: 1) == date("2028-02-29"))
        #expect(date("2026-02-28").adding(months: 1, anchorDay: 31) == date("2026-03-31"))
        #expect(date("2026-11-15").adding(months: 2) == date("2027-01-15"))
        #expect(date("2026-01-15").adding(months: -2) == date("2025-11-15"))
    }

    @Test("knows month boundaries")
    func monthBoundaries() {
        #expect(LocalDate.daysInMonth(year: 2026, month: 2) == 28)
        #expect(LocalDate.daysInMonth(year: 2028, month: 2) == 29)
        #expect(date("2026-11-14").yearMonth.description == "2026-11")
        #expect(YearMonth("2026-11")?.firstDay == date("2026-11-01"))
        #expect(YearMonth("2026-02")?.lastDay == date("2026-02-28"))
        #expect(YearMonth("2026-12")?.lastDay == date("2026-12-31"))
        #expect(YearMonth("2026-13") == nil)
    }

    @Test("uses the user's calendar day, not the UTC day")
    func calendarDay() throws {
        var edmonton = Calendar(identifier: .gregorian)
        edmonton.timeZone = try #require(TimeZone(identifier: "America/Edmonton"))
        let lateEvening = try #require(edmonton.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 23, minute: 30)))
        #expect(LocalDate(lateEvening, calendar: edmonton) == date("2026-11-14"))

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        #expect(LocalDate(lateEvening, calendar: utc) == date("2026-11-15"))
    }

    @Test("encodes as YYYY-MM-DD text")
    func codable() throws {
        let data = try JSONEncoder().encode([date("2026-11-14")])
        #expect(String(data: data, encoding: .utf8) == #"["2026-11-14"]"#)
        #expect(try JSONDecoder().decode([LocalDate].self, from: data) == [date("2026-11-14")])
    }
}

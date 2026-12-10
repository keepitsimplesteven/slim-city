import Testing
import Foundation
@testable import SlimCityCore

@Suite("DayKey")
struct DayKeyTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    @Test("derives year/month/day in the calendar's timezone")
    func derivesComponents() {
        // 2026-03-15 12:00 UTC
        let date = Date(timeIntervalSince1970: 1_773_576_000)
        let key = DayKey(date: date, calendar: utc)
        #expect(key.year == 2026)
        #expect(key.month == 3)
        #expect(key.day == 15)
    }

    @Test("timezone changes which day an instant falls on")
    func timezoneBoundary() {
        // 2026-03-15 02:00 UTC == 2026-03-14 21:00 in UTC-5
        let date = Date(timeIntervalSince1970: 1_773_540_000)
        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(secondsFromGMT: -5 * 3600)!
        let keyUTC = DayKey(date: date, calendar: utc)
        let keyEast = DayKey(date: date, calendar: eastern)
        #expect(keyUTC.day == 15)
        #expect(keyEast.day == 14) // previous day in the earlier timezone
    }

    @Test("ordering is chronological")
    func ordering() {
        #expect(DayKey(year: 2026, month: 1, day: 5) < DayKey(year: 2026, month: 2, day: 1))
        #expect(DayKey(year: 2025, month: 12, day: 31) < DayKey(year: 2026, month: 1, day: 1))
    }
}

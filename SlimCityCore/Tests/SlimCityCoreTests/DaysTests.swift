import Foundation
import Testing
@testable import SlimCityCore

@Suite("Work left and days")
struct DaysTests {
    private let data = T.data
    private func calendar(_ seconds: Int = 0) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: seconds)!
        return c
    }
    // 2026-03-15 12:00 UTC
    private let noon = Date(timeIntervalSince1970: 1_773_576_000)

    // MARK: 2.7 work left

    private func scaffold(workers: Int, wood: Decimal = 54, gathered: Decimal = 0) -> Scaffold {
        Scaffold(target: .newBuilding, cost: ResourceBundle(wood: wood), gathered: ResourceBundle(wood: gathered), workers: workers)
    }

    @Test("work left reads in the source unit and follows the worker count")
    func workLeft() {
        // remaining 18 wood, base 30, assemble 2: 0.3 progress with 1 worker, 0.2 with 2. Goal 30 minutes.
        let s1 = scaffold(workers: 1, wood: 18)
        let s2 = scaffold(workers: 2, wood: 18)
        #expect(RealLifeWork.left(.wood, scaffold: s1, goal: 30, data: data) == .amount(9, .exercise))
        #expect(RealLifeWork.left(.wood, scaffold: s2, goal: 30, data: data) == .amount(6, .exercise))
    }

    @Test("zero workers: no workers; full bar: done")
    func workLeftEdges() {
        #expect(RealLifeWork.left(.wood, scaffold: scaffold(workers: 0), goal: 30, data: data) == .noWorkers)
        #expect(RealLifeWork.left(.wood, scaffold: scaffold(workers: 1, wood: 24, gathered: 24), goal: 30, data: data) == .done)
        #expect(RealLifeWork.left(.stone, scaffold: scaffold(workers: 1), goal: 30, data: data) == .done)
    }

    @Test("gathered progress lowers the work left")
    func workLeftGathered() {
        let s = scaffold(workers: 3, wood: 54, gathered: 0)
        #expect(RealLifeWork.left(.wood, scaffold: s, goal: 30, data: data) == .amount(15, .exercise))  // 54 / 108 x 30
        let half = scaffold(workers: 3, wood: 54, gathered: 27)
        #expect(RealLifeWork.left(.wood, scaffold: half, goal: 30, data: data) == .amount(Decimal(string: "7.5")!, .exercise))
    }

    // MARK: 2.8 days

    @Test("the window is the last N days, oldest first, in the calendar's zone")
    func window() {
        let days = Days.window(now: noon, count: 3, calendar: calendar())
        #expect(days == [DayKey(year: 2026, month: 3, day: 13), DayKey(year: 2026, month: 3, day: 14),
                         DayKey(year: 2026, month: 3, day: 15)])
    }

    @Test("a time zone change at midnight moves the day")
    func zoneAtMidnight() {
        // 2026-03-15 02:00 UTC is still 03-14 in UTC-5.
        let instant = Date(timeIntervalSince1970: 1_773_540_000)
        #expect(Days.today(FixedClock(instant), calendar: calendar()).day == 15)
        #expect(Days.today(FixedClock(instant), calendar: calendar(-5 * 3600)).day == 14)
        #expect(Days.window(now: instant, count: 1, calendar: calendar(-5 * 3600)) == [DayKey(year: 2026, month: 3, day: 14)])
    }

    private func reading(_ day: Int, total: Decimal, goal: Decimal = 100) -> SourceReading {
        SourceReading(source: .move, day: DayKey(year: 2026, month: 3, day: day), total: total, goal: goal)
    }

    @Test("catch-up keeps the window, sorts oldest first, and drops older days")
    func catchUp() {
        let readings = [reading(15, total: 10), reading(1, total: 10), reading(9, total: 10), reading(8, total: 10)]
        let r = Days.prepare(readings, now: noon, calendar: calendar(), paid: PaidProgress(), data: data)
        #expect(r.readings.map(\.day.day) == [9, 15])   // 7-day window: 9 through 15
    }

    @Test("the first goal seen for a day wins")
    func firstGoalWins() {
        var paid = PaidProgress()
        let first = Days.prepare([reading(15, total: 50, goal: 100)], now: noon, calendar: calendar(), paid: paid, data: data)
        paid = first.paid
        let later = Days.prepare([reading(15, total: 50, goal: 60)], now: noon, calendar: calendar(), paid: paid, data: data)
        #expect(later.readings[0].goal == 100)
        #expect(later.paid.goals[PaidKey(source: .move, day: DayKey(year: 2026, month: 3, day: 15))] == 100)
    }

    @Test("catch-up pays every unpaid day once, each with its own cap")
    func catchUpPays() {
        let readings = [reading(14, total: 200), reading(15, total: 50)]
        let prepared = Days.prepare(readings, now: noon, calendar: calendar(), paid: PaidProgress(), data: data)
        let input = SyncInput(readings: prepared.readings, now: noon)
        let r = EarningEngine.apply(input, state: CityState(), paid: prepared.paid, log: StateLog(), data: data)
        #expect(r.payout[.food] == Decimal(200))
    }

    @Test("retroactive window: earlier days are marked paid without credit")
    func retroactive() {
        let readings = [reading(13, total: 100), reading(14, total: 300), reading(15, total: 50)]
        let r = Days.prepare(readings, now: noon, calendar: calendar(), paid: PaidProgress(), data: data, retroactiveDays: 1)
        #expect(r.readings.map(\.day.day) == [15])
        #expect(r.paid.paidAmount(.move, DayKey(year: 2026, month: 3, day: 13)) == 1)
        #expect(r.paid.paidAmount(.move, DayKey(year: 2026, month: 3, day: 14)) == Decimal(string: "1.5")!)
        let sync = EarningEngine.apply(SyncInput(readings: r.readings, now: noon), state: CityState(), paid: r.paid,
                                       log: StateLog(), data: data)
        #expect(sync.payout[.food] == 50)   // only today pays
        // a later sync of the same data pays nothing for the marked days
        let again = Days.prepare(readings, now: noon, calendar: calendar(), paid: sync.paid, data: data)
        let second = EarningEngine.apply(SyncInput(readings: again.readings, now: noon), state: CityState(),
                                         paid: again.paid, log: StateLog(), data: data)
        #expect(second.payout.isEmpty)
    }

    @Test("a retroactive window of 2 pays yesterday and today")
    func retroactiveTwo() {
        let readings = [reading(13, total: 100), reading(14, total: 100), reading(15, total: 100)]
        let r = Days.prepare(readings, now: noon, calendar: calendar(), paid: PaidProgress(), data: data, retroactiveDays: 2)
        #expect(r.readings.map(\.day.day) == [14, 15])
    }
}

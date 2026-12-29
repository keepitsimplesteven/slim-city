import Foundation
import Testing
@testable import SlimCityCore

@Suite("EarningEngine")
struct EarningEngineTests {
    private let data = T.data
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    // t0 is 1970-01-12 13:46:40 UTC, so `day` is the day of t0 and its start is before at(0).
    private let day = DayKey(year: 1970, month: 1, day: 12)
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    private func reading(_ source: Source, total: Decimal, goal: Decimal = 100, day: DayKey? = nil,
                         samples: [SourceSample] = []) -> SourceReading {
        SourceReading(source: source, day: day ?? self.day, total: total, goal: goal, samples: samples)
    }
    private func sync(
        _ readings: [SourceReading], paid: PaidProgress = PaidProgress(),
        log: StateLog = StateLog(), data: GameData? = nil, last: Date? = nil, now: Date? = nil
    ) -> SyncResult {
        EarningEngine.apply(
            SyncInput(readings: readings, now: now ?? at(10_000), lastSyncAt: last ?? at(0), calendar: utc),
            paid: paid, log: log, data: data ?? self.data)
    }
    private func farmLog(stationed: Int = 1) -> StateLog {
        StateLog(baseline: CityState(buildings: [T.building("farm", stationed: stationed)]))
    }

    @Test("ticket 03 example: ring 50%, a farm +10 and x1.1 gives 60.5 food, as one event")
    func ticket03() {
        let r = sync([reading(.move, total: 50)], log: farmLog())
        #expect(r.payout[.food] == Decimal(string: "60.5")!)
        #expect(r.events == [EarnEvent(time: at(0), resource: .food, amount: Decimal(string: "60.5")!, day: day)])
    }

    @Test("a repeat sync with no new progress pays 0")
    func repeatSync() {
        let first = sync([reading(.move, total: 50)], log: farmLog())
        let again = sync([reading(.move, total: 50)], paid: first.paid, log: farmLog())
        #expect(again.payout.isEmpty)
        #expect(again.events.isEmpty)
    }

    @Test("only the difference is paid on a later sync")
    func difference() {
        let first = sync([reading(.move, total: 50)], log: farmLog())
        let second = sync([reading(.move, total: 80)], paid: first.paid, log: farmLog())
        #expect(second.payout[.food] == Decimal(string: "36.3")!)   // (100 + 10) x 0.3 x 1.1
    }

    @Test("paid progress never goes down when the source falls")
    func neverDown() {
        let first = sync([reading(.move, total: 80)], log: farmLog())
        let lower = sync([reading(.move, total: 30)], paid: first.paid, log: farmLog())
        #expect(lower.payout.isEmpty)
        #expect(lower.paid.paidAmount(.move, day) == Decimal(string: "0.8")!)
    }

    @Test("no exercise pays nothing, even with adds")
    func noExercise() {
        #expect(sync([reading(.move, total: 0)], log: farmLog()).events.isEmpty)
    }

    @Test("progress stops at the cap; multipliers apply after it")
    func capped() {
        let r = sync([reading(.move, total: 300)], log: farmLog())
        #expect(r.paid.paidAmount(.move, day) == Decimal(string: "1.5")!)
        #expect(r.payout[.food] == Decimal(string: "181.5")!)   // (100 + 10) x 1.5 x 1.1, past 150
        #expect(r.capReached == [.food])
    }

    @Test("a capped earlier day does not mark today's resource as at the daily max")
    func capOnlyToday() {
        let yesterday = DayKey(year: 1970, month: 1, day: 11)
        let r = sync(
            [reading(.move, total: 300, day: yesterday), reading(.move, total: 50),
             reading(.exercise, total: 300, day: yesterday), reading(.exercise, total: 10)],
            log: farmLog())
        #expect(r.capReached.isEmpty)
        let capped = sync([reading(.move, total: 50, day: yesterday), reading(.move, total: 300)], log: farmLog())
        #expect(capped.capReached == [.food])
    }

    @Test("the cap is per source and per day")
    func perDay() {
        let other = DayKey(year: 1970, month: 1, day: 11)
        let r = sync([reading(.move, total: 100), reading(.move, total: 100, day: other)])
        #expect(r.payout[.food] == 200)
    }

    @Test("each source pays its own resource")
    func sources() {
        let r = sync([reading(.exercise, total: 100), reading(.stand, total: 50, goal: 12),
                      reading(.steps, total: 5000, goal: 10_000)])
        #expect(r.payout[.wood] == 30)
        #expect(r.payout[.stone] == 12 * Decimal(string: "1.5")!)  // 50/12 caps at 1.5
        #expect(r.payout[.gold] == 50)
    }

    @Test("a goal of 0 pays nothing and does not trap")
    func zeroGoal() {
        #expect(sync([reading(.move, total: 5, goal: 0)]).payout.isEmpty)
    }

    @Test("a sync changes no wallet and no bar: it only returns events")
    func eventsOnly() {
        let scaffold = T.building("farm", status: .scaffold, scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 24), workers: 2))
        let r = sync([reading(.exercise, total: 100)], log: StateLog(baseline: CityState(buildings: [scaffold])))
        #expect(r.payout[.wood] == 30)
        #expect(r.events.count == 1)
    }

    // MARK: pricing by sample start time

    @Test("samples are priced at their start time: each part has its own event time")
    func splitBySample() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 1), at: at(500))
        let samples = [
            SourceSample(start: at(0), end: at(100), value: 30),
            SourceSample(start: at(1000), end: at(1100), value: 70),
        ]
        let r = sync([reading(.move, total: 100, samples: samples)], log: log)
        // part 0.3 at stationed 0: 110 x 0.3 = 33. part 0.7 at stationed 1: 110 x 0.7 x 1.1 = 84.7.
        #expect(r.payout[.food] == Decimal(string: "117.7")!)
        #expect(r.events.map(\.time) == [at(0), at(1000)])
        #expect(r.events.map(\.amount) == [33, Decimal(string: "84.7")!])
    }

    @Test("a workout that spans a change is priced with the state before it")
    func spansChange() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 2), at: at(50))
        let samples = [SourceSample(start: at(0), end: at(100), value: 100)]
        #expect(sync([reading(.move, total: 100, samples: samples)], log: log).payout[.food] == 110)
    }

    @Test("no samples: priced at the last sync time when it is on the same day")
    func noSamples() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 1), at: at(500))
        let before = sync([reading(.move, total: 100)], log: log, last: at(100))
        let after = sync([reading(.move, total: 100)], log: log, last: at(600))
        #expect(before.payout[.food] == 110)
        #expect(after.payout[.food] == Decimal(string: "121")!)
        #expect(before.events.map(\.time) == [at(100)])
    }

    @Test("example F: day 2 progress with no samples is stamped at the start of day 2")
    func midnight() throws {
        let cal = utc
        let day1Evening = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 20)))
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 7)))
        let day2 = DayKey(year: 2026, month: 3, day: 15)
        let midnight = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15)))
        let r = sync([reading(.exercise, total: 50, day: day2)], last: day1Evening, now: now)
        #expect(r.events.map(\.time) == [midnight])
        #expect(r.events.first?.day == day2)
    }

    @Test("no-samples progress is never stamped later than now")
    func neverFuture() throws {
        let day = DayKey(year: 2026, month: 3, day: 15)
        let midnight = try #require(utc.date(from: DateComponents(year: 2026, month: 3, day: 15)))
        let now = midnight.addingTimeInterval(-60)    // a clock behind the day's start
        let r = sync([reading(.move, total: 50, day: day)], last: now.addingTimeInterval(-3600), now: now)
        #expect(r.events.map(\.time) == [now])
    }

    @Test("a workout split across two days pays each day its ring total")
    func twoDays() throws {
        let cal = utc
        let d1 = DayKey(year: 2026, month: 3, day: 14), d2 = DayKey(year: 2026, month: 3, day: 15)
        let beforeMidnight = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 23, minute: 30)))
        let afterMidnight = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 0, minute: 10)))
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 8)))
        // 20 minutes of exercise before midnight, 10 after; goal 30.
        let r = sync([
            reading(.exercise, total: 20, goal: 30, day: d1,
                    samples: [SourceSample(start: beforeMidnight, end: beforeMidnight.addingTimeInterval(1200), value: 20)]),
            reading(.exercise, total: 10, goal: 30, day: d2,
                    samples: [SourceSample(start: afterMidnight, end: afterMidnight.addingTimeInterval(600), value: 10)]),
        ], last: beforeMidnight, now: now)
        #expect(r.events.map(\.day) == [d1, d2])
        #expect(r.events.map(\.time) == [beforeMidnight, afterMidnight])
        // 30 wood x 20/30 and x 10/30
        let near = Decimal(string: "0.000000001")!
        #expect(abs(r.events[0].amount - 20) < near && abs(r.events[1].amount - 10) < near)
        #expect(abs(r.paid.paidAmount(.exercise, d1) + r.paid.paidAmount(.exercise, d2) - 1) < near)
    }

    // MARK: hooks

    private func with(hook name: String) -> GameData {
        var hooks = data.hooks
        hooks[name] = Hook(on: true, note: "test")
        return GameData(replacingHooks: hooks, of: data)
    }

    @Test("hooks are off by default: typed-in samples count, no overflow")
    func hooksOff() {
        let samples = [SourceSample(start: at(0), end: at(10), value: 1, userEntered: true)]
        let r = sync([reading(.move, total: 100, samples: samples)])
        #expect(r.payout[.food] == 100)
        let over = sync([reading(.move, total: 200)])
        #expect(over.paid.paidAmount(.move, day) == Decimal(string: "1.5")!)
    }

    @Test("typed-in filter on: flagged samples are dropped before the split")
    func typedIn() {
        let samples = [
            SourceSample(start: at(0), end: at(10), value: 5, userEntered: true),
            SourceSample(start: at(20), end: at(30), value: 5),
        ]
        let on = with(hook: "typedInFilter")
        let r = sync([reading(.move, total: 100, samples: samples)], data: on)
        #expect(r.payout[.food] == 100)       // the one real sample takes the whole part
        let allTyped = sync([reading(.move, total: 100, samples: [samples[0]])], data: on)
        #expect(allTyped.payout.isEmpty)
        #expect(allTyped.paid.paidAmount(.move, day) == 1)
    }

    @Test("ring overflow on: progress past the cap pays at half rate up to 2.0")
    func overflow() {
        let r = sync([reading(.move, total: 300)], data: with(hook: "ringOverflow"))
        #expect(r.paid.paidAmount(.move, day) == Decimal(string: "1.75")!)   // 1.5 + (2.0 - 1.5) x 0.5
        #expect(r.payout[.food] == 175)
    }

    @Test("gold has no daily max: steps past the goal pay half, with no cap")
    func goldOverflow() throws {
        let real = try GameData.load()
        let base = try #require(real.rule(for: .gold)).base
        let r = sync([reading(.steps, total: 30_000, goal: 10_000)], data: real)
        #expect(r.payout[.gold] == base * 2)               // 100% in full, then 200% at half: 1 + 1
        #expect(r.capReached.isEmpty)
        #expect(real.dailyCap(for: .gold) == nil)
        #expect(real.dailyCap(for: .food) == real.earning.cap)
        // A second sync with more steps pays only the new part, still at half.
        let more = sync([reading(.steps, total: 40_000, goal: 10_000)], paid: r.paid, data: real)
        #expect(more.payout[.gold] == base / 2 * 1)
    }

    @Test("the daily total is (base + building adds) x multipliers")
    func dailyTotal() {
        let city = CityState(buildings: [T.building("farm", stationed: 1)])
        #expect(EarningEngine.dailyTotal(.food, in: city, data: data) == Decimal(string: "121")!)   // (100 + 10) x 1.1
        #expect(EarningEngine.dailyTotal(.food, in: CityState(), data: data) == 100)
        let parts = EarningEngine.breakdown(.food, in: city, data: data)
        #expect(parts.base == 100 && parts.buildingBonus == 10)
        #expect(parts.workerMultiplier == Decimal(string: "1.1")! && parts.otherMultiplier == 1)
    }
}

import Foundation
import Testing
@testable import SlimCityCore

/// The owner's story, end to end with fixed clocks and fake readings (task 7.1).
@Suite("Stockpile scenarios (R3, R7, R9, R10)")
struct StockpileScenarioTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    private let t0 = Date(timeIntervalSince1970: 5_000_000)
    private func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
    private let near = Decimal(string: "0.000000001")!

    /// 240 a day is 10 an hour for one worker. Curve [0, 1, 1.5, 1.8].
    private var data: GameData {
        let c = T.data.construction
        let rules = ConstructionRules(
            workerCurve: c.workerCurve, maxWorkersPerScaffold: c.maxWorkersPerScaffold,
            maxOpenScaffolds: c.maxOpenScaffolds, scaffoldBaseWeight: c.scaffoldBaseWeight,
            pullPerDay: ["food": 240, "wood": 240, "stone": 240, "gold": 240],
            reserveResources: c.reserveResources, precision: c.precision)
        return GameData(replacingConstruction: rules, of: T.data)
    }

    private func place(_ state: CityState, _ id: String, _ column: Int, _ row: Int, mode: ConstructionMode = .timed) throws -> (CityState, UUID) {
        let r = try ConstructionEngine.place(id, anchor: GridPosition(column: column, row: row), in: state, data: data, mode: mode)
        guard case .placed(let b) = r.changes[0] else { fatalError() }
        return (r.state, b.id)
    }

    /// Keeps only the wood part of each scaffold's cost, so the numbers below stay simple.
    private func woodOnly(_ state: CityState) -> CityState {
        var s = state
        for i in s.buildings.indices {
            if let cost = s.buildings[i].scaffold?.cost { s.buildings[i].scaffold?.cost = ResourceBundle(wood: cost[.wood]) }
        }
        return s
    }

    // MARK: 1. place 3 scaffolds with 2, 1 and 0 workers; earn during the gap; open after it

    @Test("the owner's story: three scaffolds, a workout in the gap, the app opens later")
    func story() throws {
        var s = CityState(wallet: ResourceBundle(wood: 100), buildings: [T.building("hall", at: GridPosition(column: -4, row: -4))])
        let (s1, a) = try place(s, "farm", 0, 0); s = s1
        let (s2, b) = try place(s, "farm", -4, 0); s = s2
        let (s3, c) = try place(s, "farm", 0, -4); s = s3
        #expect(s.wallet == ResourceBundle(wood: 100))                   // placing is free
        s = woodOnly(s).applying([.workersChanged(id: a, count: 2), .workersChanged(id: b, count: 1), .workersChanged(id: c, count: 0)])
        let costA = try #require(s.building(a)?.scaffold).cost[.wood]    // 24
        let costB = try #require(s.building(b)?.scaffold).cost[.wood]    // 28.8

        // A 30 wood workout at +2 h, and the app is opened 10 h after placing.
        let day = DayKey(year: 1970, month: 2, day: 28)
        let events = [EarnEvent(time: h(2), resource: .wood, amount: 30, day: day)]
        let replay = ConstructionReplay.run(s, events: events, food: FoodState(lastFoodAt: t0), from: t0, to: h(10), data: data)

        // A: 2 workers pull 15 an hour and fill at 24 / 15 = 1.6 h.
        let ready = replay.changes.compactMap { t -> (UUID, Date)? in
            if case .ready(let id) = t.change { return (id, t.time) } else { return nil }
        }
        #expect(ready.count == 2)
        #expect(ready.first { $0.0 == a }?.1 == h(1.6))
        // B: pulled 10 an hour for 2 h (20), then the workout covers the last 8.8. A is ready, C has no weight.
        #expect(ready.first { $0.0 == b }?.1 == h(2))
        let after = replay.state
        #expect(after.building(a)?.status == .ready)
        #expect(after.building(b)?.status == .ready)
        #expect(after.building(c)?.scaffold?.gathered == .zero)         // no worker, no share, no pull
        #expect(after.building(c)?.status == .scaffold)
        #expect(after.building(a)?.scaffold?.gathered[.wood] == costA)
        #expect(after.building(b)?.scaffold?.gathered[.wood] == costB)
        // Stock: 100 - 24 (A pulled) - 20 (B pulled) + 21.2 (the workout's rest).
        #expect(after.wallet[.wood] == Decimal(string: "77.2")!)
        #expect(replay.earnedToStock[.wood] == Decimal(string: "21.2")!)

        // The overnight report lists both gains, their ready times and the stockpile.
        let report = try #require(OvernightReport.make(events: events, replay: replay))
        #expect(report.scaffolds.count == 2)
        let lineB = try #require(report.scaffolds.first { $0.id == b })
        #expect(lineB.earned[.wood] == Decimal(string: "8.8")!)
        #expect(lineB.pulled[.wood] == 20)
        #expect(lineB.readyAt == h(2))
        #expect(report.scaffolds.first { $0.id == a }?.earned.isEmpty == true)
        #expect(report.toStockpile[.wood] == Decimal(string: "21.2")!)
        #expect(report.dayPayouts == [OvernightReport.DayPayout(day: day, amount: ResourceBundle(wood: 30))])
    }

    @Test("the same story in one call or ten one-hour calls gives the same city")
    func storyIsLiveEquivalent() throws {
        var s = CityState(wallet: ResourceBundle(wood: 100), buildings: [T.building("hall", at: GridPosition(column: -4, row: -4))])
        let (s1, a) = try place(s, "farm", 0, 0); s = s1
        let (s2, b) = try place(s, "farm", -4, 0); s = s2
        s = woodOnly(s).applying([.workersChanged(id: a, count: 2), .workersChanged(id: b, count: 1)])
        let day = DayKey(year: 1970, month: 2, day: 28)
        let events = [EarnEvent(time: h(2.5), resource: .wood, amount: 30, day: day)]
        let once = ConstructionReplay.run(s, events: events, food: FoodState(lastFoodAt: t0), from: t0, to: h(10), data: data)
        var live = s
        var food = FoodState(lastFoodAt: t0)
        for hour in 0..<10 {
            let window = events.filter { $0.time > h(Double(hour)) && $0.time <= h(Double(hour + 1)) }
            let step = ConstructionReplay.run(live, events: window, food: food, from: h(Double(hour)), to: h(Double(hour + 1)), data: data)
            live = step.state
            food = step.food
        }
        #expect(abs(once.state.wallet[.wood] - live.wallet[.wood]) < near)
        for (x, y) in zip(once.state.buildings, live.buildings) {
            #expect(x.status == y.status)
            #expect(abs((x.scaffold?.gathered[.wood] ?? 0) - (y.scaffold?.gathered[.wood] ?? 0)) < near)
        }
    }

    // MARK: 2. instant mode

    @Test("instant mode: the cost leaves the stockpile and the building is ready at once")
    func instant() throws {
        var s = CityState(wallet: ResourceBundle(wood: 120, gold: 100), buildings: [T.building("hall", at: GridPosition(column: -4, row: -4))])
        let (s1, id) = try place(s, "farm", 0, 0, mode: .instant); s = s1
        #expect(s.building(id)?.status == .ready)
        #expect(s.wallet == ResourceBundle(wood: 96, gold: 70))          // farm: 24 wood, 30 gold
        let replay = ConstructionReplay.run(s, events: [], food: FoodState(lastFoodAt: t0), from: t0, to: h(5), data: data, mode: .instant)
        #expect(replay.state.wallet == s.wallet)                          // nothing pulls
        let opened = try ConstructionEngine.open(id, in: replay.state).state
        #expect(opened.building(id)?.status == .open)
        #expect(opened.building(id)?.costPaid == ResourceBundle(wood: 24, gold: 30))
        // A short stockpile is refused and changes nothing.
        let poor = CityState(wallet: ResourceBundle(wood: 23, gold: 100), buildings: s.buildings.filter { $0.id != id })
        #expect(throws: PlacementError.notEnoughResources) {
            try ConstructionEngine.place("farm", anchor: GridPosition(column: 0, row: 0), in: poor, data: data, mode: .instant)
        }
    }

    // MARK: 3. a workout across midnight

    @Test("a workout across midnight pays each day its own ring total, at the right times")
    func midnight() throws {
        let cal = utc
        let d1 = DayKey(year: 2026, month: 3, day: 14), d2 = DayKey(year: 2026, month: 3, day: 15)
        let beforeMidnight = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 23, minute: 30)))
        let lastSync = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 23, minute: 40)))
        let midnight = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15)))
        let now = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 2)))
        let start = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 14, hour: 23)))

        // Day 1: 20 of 30 minutes, with a sample. Day 2: 10 minutes, no samples yet (the watch is late).
        let readings = [
            SourceReading(source: .exercise, day: d1, total: 20, goal: 30,
                          samples: [SourceSample(start: beforeMidnight, end: lastSync, value: 20)]),
            SourceReading(source: .exercise, day: d2, total: 10, goal: 30),
        ]
        let earning = EarningEngine.apply(
            SyncInput(readings: readings, now: now, lastSyncAt: lastSync, calendar: cal),
            paid: PaidProgress(), log: StateLog(), data: data)
        #expect(earning.events.map(\.day) == [d1, d2])
        #expect(earning.events.map(\.time) == [beforeMidnight, midnight])   // day 2 is stamped at its start
        #expect(abs(earning.events[0].amount - 20) < near && abs(earning.events[1].amount - 10) < near)

        // A scaffold with one worker takes both, in order. It is not ready, so everything lands on it.
        let scaffold = T.building("farm", status: .scaffold, scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 500), workers: 1))
        let city = CityState(buildings: [scaffold])
        let replay = ConstructionReplay.run(city, events: earning.events, food: FoodState(lastFoodAt: start), from: start, to: now, data: data)
        let gathered = try #require(replay.state.building(scaffold.id)?.scaffold?.gathered[.wood])
        #expect(abs(gathered - 30) < near)                                  // 20 + 10: each day's ring total, no more
        // A repeat sync pays nothing new.
        let again = EarningEngine.apply(
            SyncInput(readings: readings, now: now, lastSyncAt: now, calendar: cal), paid: earning.paid, log: StateLog(), data: data)
        #expect(again.events.isEmpty)
    }
}

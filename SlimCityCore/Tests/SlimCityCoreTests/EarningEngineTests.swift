import Foundation
import Testing
@testable import SlimCityCore

@Suite("EarningEngine")
struct EarningEngineTests {
    private let data = T.data
    private let day = DayKey(year: 2026, month: 3, day: 15)
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    private func reading(_ source: Source, total: Decimal, goal: Decimal = 100, day: DayKey? = nil,
                         samples: [SourceSample] = []) -> SourceReading {
        SourceReading(source: source, day: day ?? self.day, total: total, goal: goal, samples: samples)
    }
    private func sync(
        _ readings: [SourceReading], state: CityState, paid: PaidProgress = PaidProgress(),
        log: StateLog? = nil, data: GameData? = nil, last: Date? = nil
    ) -> SyncResult {
        EarningEngine.apply(
            SyncInput(readings: readings, now: at(10_000), lastSyncAt: last ?? at(0)),
            state: state, paid: paid, log: log ?? StateLog(baseline: state), data: data ?? self.data)
    }
    private func farmCity(stationed: Int = 1) -> CityState {
        CityState(buildings: [T.building("farm", stationed: stationed)])
    }

    @Test("ticket 03 example: ring 50%, a farm +10 and x1.1 gives 60.5 food")
    func ticket03() {
        let r = sync([reading(.move, total: 50)], state: farmCity())
        #expect(r.payout[.food] == Decimal(string: "60.5")!)
        #expect(r.state.wallet[.food] == Decimal(string: "60.5")!)
    }

    @Test("a repeat sync with no new progress pays 0")
    func repeatSync() {
        let first = sync([reading(.move, total: 50)], state: farmCity())
        let again = sync([reading(.move, total: 50)], state: first.state, paid: first.paid, log: StateLog(baseline: farmCity()))
        #expect(again.payout.isEmpty)
        #expect(again.state.wallet == first.state.wallet)
    }

    @Test("only the difference is paid on a later sync")
    func difference() {
        let first = sync([reading(.move, total: 50)], state: farmCity())
        let second = sync([reading(.move, total: 80)], state: first.state, paid: first.paid, log: StateLog(baseline: farmCity()))
        #expect(second.payout[.food] == Decimal(string: "36.3")!)   // (100 + 10) x 0.3 x 1.1
    }

    @Test("paid progress never goes down when the source falls")
    func neverDown() {
        let first = sync([reading(.move, total: 80)], state: farmCity())
        let lower = sync([reading(.move, total: 30)], state: first.state, paid: first.paid, log: StateLog(baseline: farmCity()))
        #expect(lower.payout.isEmpty)
        #expect(lower.paid.paidAmount(.move, day) == Decimal(string: "0.8")!)
    }

    @Test("no exercise pays nothing, even with adds")
    func noExercise() {
        let r = sync([reading(.move, total: 0)], state: farmCity())
        #expect(r.payout.isEmpty)
    }

    @Test("progress stops at the cap; multipliers apply after it")
    func capped() {
        let r = sync([reading(.move, total: 300)], state: farmCity())
        #expect(r.paid.paidAmount(.move, day) == Decimal(string: "1.5")!)
        #expect(r.payout[.food] == Decimal(string: "181.5")!)   // (100 + 10) x 1.5 x 1.1, past 150
        #expect(r.capReached == [.food])
    }

    @Test("a capped earlier day does not mark today's resource as at the daily max")
    func capOnlyToday() {
        let yesterday = DayKey(year: 2026, month: 3, day: 14)
        let r = sync(
            [reading(.move, total: 300, day: yesterday), reading(.move, total: 50),
             reading(.exercise, total: 300, day: yesterday), reading(.exercise, total: 10)],
            state: farmCity())
        #expect(r.capReached.isEmpty)
        let capped = sync([reading(.move, total: 50, day: yesterday), reading(.move, total: 300)], state: farmCity())
        #expect(capped.capReached == [.food])
    }

    @Test("the cap is per source and per day")
    func perDay() {
        let other = DayKey(year: 2026, month: 3, day: 14)
        let r = sync([reading(.move, total: 100), reading(.move, total: 100, day: other)], state: CityState())
        #expect(r.payout[.food] == 200)
    }

    @Test("each source pays its own resource")
    func sources() {
        let r = sync([reading(.exercise, total: 100), reading(.stand, total: 50, goal: 12),
                      reading(.steps, total: 5000, goal: 10_000)], state: CityState())
        #expect(r.payout[.wood] == 30)
        #expect(r.payout[.stone] == 12 * Decimal(string: "1.5")!)  // 50/12 caps at 1.5
        #expect(r.payout[.gold] == 50)
    }

    @Test("a goal of 0 pays nothing and does not trap")
    func zeroGoal() {
        #expect(sync([reading(.move, total: 5, goal: 0)], state: CityState()).payout.isEmpty)
    }

    // MARK: pricing by sample start time

    @Test("progress is split by sample size and each part priced at its start")
    func splitBySample() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 1), at: at(500))
        let samples = [
            SourceSample(start: at(0), end: at(100), value: 30),
            SourceSample(start: at(1000), end: at(1100), value: 70),
        ]
        let r = sync([reading(.move, total: 100, samples: samples)], state: log.latest, log: log)
        // part 0.3 at stationed 0: 110 x 0.3 = 33. part 0.7 at stationed 1: 110 x 0.7 x 1.1 = 84.7.
        #expect(r.payout[.food] == Decimal(string: "117.7")!)
    }

    @Test("a workout that spans a change is priced with the state before it")
    func spansChange() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 2), at: at(50))
        let samples = [SourceSample(start: at(0), end: at(100), value: 100)]
        let r = sync([reading(.move, total: 100, samples: samples)], state: log.latest, log: log)
        #expect(r.payout[.food] == 110)
    }

    @Test("no samples: priced at the last sync time")
    func noSamples() {
        let farm = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [farm]))
        log.append(.stationedChanged(id: farm.id, count: 1), at: at(500))
        let before = sync([reading(.move, total: 100)], state: log.latest, log: log, last: at(100))
        let after = sync([reading(.move, total: 100)], state: log.latest, log: log, last: at(600))
        #expect(before.payout[.food] == 110)
        #expect(after.payout[.food] == Decimal(string: "121")!)
    }

    // MARK: bars

    private func scaffoldCity(workers: Int, cost: ResourceBundle = ResourceBundle(wood: 24, gold: 30)) -> (CityState, UUID) {
        let b = T.building("farm", status: .scaffold,
                           scaffold: Scaffold(target: .newBuilding, cost: cost, workers: workers))
        return (CityState(buildings: [b]), b.id)
    }

    @Test("bar fill: 30 wood-worth with 1 worker caps at the 24 cost and the farm turns ready")
    func barFillCapped() {
        let (s, id) = scaffoldCity(workers: 1)
        let r = sync([reading(.exercise, total: 100)], state: s)
        #expect(r.barFills[id] == ResourceBundle(wood: 24))
        #expect(r.state.building(id)?.scaffold?.gathered == ResourceBundle(wood: 24))
        #expect(r.readyIDs.isEmpty)       // the gold bar is still empty
        let done = sync([reading(.exercise, total: 100), reading(.steps, total: 10_000, goal: 10_000)], state: s)
        #expect(done.readyIDs == [id])
        #expect(done.state.building(id)?.status == .ready)
        #expect(done.changes == [.ready(id: id)])
        #expect(done.state.building(id)?.scaffold?.workers == 0)
    }

    @Test("fill = base x progress x curve(workers)")
    func curveFill() {
        let big = ResourceBundle(wood: 1000)
        for (workers, expected) in [(1, Decimal(15)), (2, Decimal(string: "22.5")!), (3, Decimal(27))] {
            let (s, id) = scaffoldCity(workers: workers, cost: big)
            let r = sync([reading(.exercise, total: 50)], state: s)
            // 30 x 0.5 x curve
            #expect(r.barFills[id]?[.wood] == expected)
        }
    }

    @Test("zero workers fill nothing")
    func zeroWorkers() {
        let (s, id) = scaffoldCity(workers: 0)
        let r = sync([reading(.exercise, total: 100)], state: s)
        #expect(r.barFills[id] == nil)
        #expect(r.state.building(id)?.scaffold?.gathered == .zero)
    }

    @Test("the fill uses the worker count when the exercise started")
    func workersAtStart() {
        let (s, id) = scaffoldCity(workers: 0, cost: ResourceBundle(wood: 1000))
        var log = StateLog(baseline: s)
        log.append(.workersChanged(id: id, count: 2), at: at(50))
        let samples = [SourceSample(start: at(0), end: at(100), value: 1)]
        let r = sync([reading(.exercise, total: 50, samples: samples)], state: log.latest, log: log)
        #expect(r.barFills[id] == nil)
    }

    @Test("a scaffold cancelled since the exercise started gets no fill")
    func cancelledScaffold() {
        let (s, id) = scaffoldCity(workers: 1)
        var log = StateLog(baseline: s)
        log.append(.cancelled(id: id), at: at(500))
        let samples = [SourceSample(start: at(0), end: at(100), value: 1)]
        let r = sync([reading(.exercise, total: 50, samples: samples)], state: log.latest, log: log)
        #expect(r.barFills.isEmpty)
    }

    @Test("a ready building and an upgrade scaffold: only unfinished bars fill")
    func upgradeBars() {
        var farm = T.building("farm", stationed: 0,
                              scaffold: Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 24, gold: 20), workers: 1))
        farm.status = .open
        let r = sync([reading(.exercise, total: 100)], state: CityState(buildings: [farm]))
        #expect(r.barFills[farm.id]?[.wood] == 24)
    }

    @Test("a scaffold with a zero-cost bar is not auto-ready")
    func emptyCost() {
        let (s, id) = scaffoldCity(workers: 1, cost: .zero)
        let r = sync([reading(.exercise, total: 100)], state: s)
        #expect(r.readyIDs.isEmpty)
        #expect(r.state.building(id)?.status == .scaffold)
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
        let r = sync([reading(.move, total: 100, samples: samples)], state: CityState())
        #expect(r.payout[.food] == 100)
        let over = sync([reading(.move, total: 200)], state: CityState())
        #expect(over.paid.paidAmount(.move, day) == Decimal(string: "1.5")!)
    }

    @Test("typed-in filter on: flagged samples are dropped before the split")
    func typedIn() {
        let samples = [
            SourceSample(start: at(0), end: at(10), value: 5, userEntered: true),
            SourceSample(start: at(20), end: at(30), value: 5),
        ]
        let on = with(hook: "typedInFilter")
        let r = sync([reading(.move, total: 100, samples: samples)], state: CityState(), data: on)
        #expect(r.payout[.food] == 100)       // the one real sample takes the whole part
        let allTyped = sync([reading(.move, total: 100, samples: [samples[0]])], state: CityState(), data: on)
        #expect(allTyped.payout.isEmpty)
        #expect(allTyped.paid.paidAmount(.move, day) == 1)
    }

    @Test("ring overflow on: progress past the cap pays at half rate up to 2.0")
    func overflow() {
        let on = with(hook: "ringOverflow")
        let r = sync([reading(.move, total: 300)], state: CityState(), data: on)
        #expect(r.paid.paidAmount(.move, day) == Decimal(string: "1.75")!)   // 1.5 + (2.0 - 1.5) x 0.5
        #expect(r.payout[.food] == 175)
    }
}

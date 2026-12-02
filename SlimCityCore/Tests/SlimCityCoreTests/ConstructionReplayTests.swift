import Foundation
import Testing
@testable import SlimCityCore

@Suite("ConstructionReplay (R3, R6, R7)")
struct ConstructionReplayTests {
    private let t0 = Date(timeIntervalSince1970: 3_000_000)
    private func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
    private let day = DayKey(year: 1970, month: 2, day: 4)

    /// 240 a day is 10 an hour for one worker, for every resource. Curve [0, 1, 1.5, 1.8].
    private var data: GameData {
        let c = T.data.construction
        let rules = ConstructionRules(
            workerCurve: c.workerCurve, maxWorkersPerScaffold: c.maxWorkersPerScaffold,
            maxOpenScaffolds: c.maxOpenScaffolds, scaffoldBaseWeight: c.scaffoldBaseWeight,
            pullPerDay: ["food": 240, "wood": 240, "stone": 240, "gold": 240],
            reserveResources: c.reserveResources, precision: c.precision)
        return GameData(replacingConstruction: rules, of: T.data)
    }
    private func data(baseWeight: Decimal) -> GameData {
        let c = T.data.construction
        let rules = ConstructionRules(
            workerCurve: c.workerCurve, maxWorkersPerScaffold: c.maxWorkersPerScaffold,
            maxOpenScaffolds: c.maxOpenScaffolds, scaffoldBaseWeight: baseWeight,
            pullPerDay: ["food": 240, "wood": 240, "stone": 240, "gold": 240],
            reserveResources: c.reserveResources, precision: c.precision)
        return GameData(replacingConstruction: rules, of: T.data)
    }

    private func scaffold(_ cost: ResourceBundle, workers: Int, upgrade: Bool = false) -> PlacedBuilding {
        T.building("farm", status: upgrade ? .open : .scaffold,
                   scaffold: Scaffold(target: upgrade ? .upgrade("farm.1") : .newBuilding, cost: cost, workers: workers))
    }
    private func city(wallet: ResourceBundle = .zero, _ buildings: PlacedBuilding...) -> CityState {
        CityState(wallet: wallet, buildings: buildings)
    }
    private func earn(_ r: ResourceType, _ amount: Decimal, at time: Date) -> EarnEvent {
        EarnEvent(time: time, resource: r, amount: amount, day: day)
    }
    private func run(_ s: CityState, _ events: [EarnEvent] = [], food: FoodState? = nil, from: Date? = nil,
                     to: Date, data: GameData? = nil, mode: ConstructionMode = .timed) -> ReplayResult {
        ConstructionReplay.run(s, events: events, food: food ?? FoodState(lastFoodAt: from ?? t0),
                               from: from ?? t0, to: to, data: data ?? self.data, mode: mode)
    }
    private func gathered(_ r: ReplayResult, _ b: PlacedBuilding, _ type: ResourceType = .wood) -> Decimal {
        r.state.building(b.id)?.scaffold?.gathered[type] ?? -1
    }
    private let wood100 = ResourceBundle(wood: 100)

    // MARK: example A, B

    @Test("example A: pull, then an earn goes to the scaffold, then pull again")
    func exampleA() {
        let s = scaffold(wood100, workers: 1)
        let r = run(city(wallet: ResourceBundle(wood: 30), s), [earn(.wood, 25, at: h(0.5))], to: h(2))
        #expect(gathered(r, s) == 45)
        #expect(r.state.wallet[.wood] == 10)
        #expect(r.lastPullAt == h(2))
    }

    @Test("example B: the stock runs dry, then an earn lands on the scaffold")
    func exampleB() {
        let s = scaffold(wood100, workers: 1)
        let dry = run(city(wallet: ResourceBundle(wood: 10), s), to: h(2))
        #expect(gathered(dry, s) == 10)
        #expect(dry.state.wallet[.wood] == 0)
        let later = run(city(wallet: ResourceBundle(wood: 10), s), [earn(.wood, 25, at: h(1.5))], to: h(2))
        #expect(gathered(later, s) == 35)
        #expect(later.state.wallet[.wood] == 0)
    }

    @Test("zero workers pull nothing")
    func noWorkers() {
        let s = scaffold(wood100, workers: 0)
        let r = run(city(wallet: ResourceBundle(wood: 100), s), to: h(5))
        #expect(gathered(r, s) == 0)
        #expect(r.state.wallet[.wood] == 100)
        #expect(r.changes.isEmpty)
    }

    // MARK: example C

    @Test("example C: 60 wood over scaffolds with 2, 1 and 0 workers splits 40, 20, 0")
    func exampleC() {
        let a = scaffold(wood100, workers: 2), b = scaffold(wood100, workers: 1), c = scaffold(wood100, workers: 0)
        let r = run(city(a, b, c), [earn(.wood, 60, at: t0)], to: t0)
        #expect([gathered(r, a), gathered(r, b), gathered(r, c)] == [40, 20, 0])
        #expect(r.state.wallet.isEmpty)
    }

    @Test("example C: a capped scaffold hands its surplus to the next, and the rest goes to stock")
    func exampleCCap() {
        let a = scaffold(ResourceBundle(wood: 30), workers: 2), b = scaffold(wood100, workers: 1)
        let r = run(city(a, b), [earn(.wood, 60, at: t0)], to: t0)
        #expect(gathered(r, a) == 30)           // ready
        #expect(gathered(r, b) == 30)           // 20 + 10 passed on
        let both = run(city(scaffold(ResourceBundle(wood: 30), workers: 2), scaffold(ResourceBundle(wood: 10), workers: 1)),
                       [earn(.wood, 60, at: t0)], to: t0)
        #expect(both.state.wallet[.wood] == 20)
        #expect(both.earnedToStock[.wood] == 20)
    }

    @Test("base weight 1 turns 2, 1, 0 workers into 3:2:1")
    func baseWeight() {
        let a = scaffold(wood100, workers: 2), b = scaffold(wood100, workers: 1), c = scaffold(wood100, workers: 0)
        let r = run(city(a, b, c), [earn(.wood, 60, at: t0)], to: t0, data: data(baseWeight: 1))
        #expect([gathered(r, a), gathered(r, b), gathered(r, c)] == [30, 20, 10])
    }

    @Test("every weight 0: everything goes to the stockpile")
    func allZeroWeight() {
        let a = scaffold(wood100, workers: 0)
        let r = run(city(a), [earn(.wood, 60, at: t0)], to: t0)
        #expect(gathered(r, a) == 0)
        #expect(r.state.wallet[.wood] == 60)
    }

    // MARK: ready times

    @Test("a scaffold filled by the stock turns ready at the true fill time")
    func readyByPull() {
        let a = scaffold(ResourceBundle(wood: 10), workers: 1), b = scaffold(wood100, workers: 1)
        let r = run(city(wallet: ResourceBundle(wood: 100), a, b), to: h(3))
        let ready = r.changes.filter { if case .ready = $0.change { return true } else { return false } }
        #expect(ready == [TimedChange(time: h(1), change: .ready(id: a.id))])
        #expect(r.state.building(a.id)?.status == .ready)
        #expect(r.state.building(a.id)?.scaffold?.workers == 0)
        #expect(gathered(r, b) == 30)
        #expect(r.state.wallet[.wood] == 60)       // 100 - 10 - 30
    }

    @Test("a scaffold that fills mid-gap frees its share for the next earn")
    func fillFreesShare() {
        let a = scaffold(ResourceBundle(wood: 20), workers: 2), b = scaffold(wood100, workers: 1)
        let r = run(city(a, b), [earn(.wood, 60, at: h(0.1)), earn(.wood, 10, at: h(0.2))], to: h(0.3))
        #expect(gathered(r, a) == 20)
        #expect(gathered(r, b) == 50)          // 40 from the first (20 + 20 passed on), 10 from the second
        let ready = r.changes.first { if case .ready(let id) = $0.change { return id == a.id } else { return false } }
        #expect(ready?.time == h(0.1))
    }

    @Test("aggregated changes: one earned and one pulled per scaffold, stamped at the end")
    func aggregated() {
        let a = scaffold(wood100, workers: 1)
        let r = run(city(wallet: ResourceBundle(wood: 30), a), [earn(.wood, 25, at: h(0.5)), earn(.wood, 5, at: h(1))], to: h(2))
        #expect(r.changes == [
            TimedChange(time: h(2), change: .earned(id: a.id, amount: ResourceBundle(wood: 30))),
            TimedChange(time: h(2), change: .pulled(id: a.id, amount: ResourceBundle(wood: 20))),
        ])
        // The baseline plus the changes gives the same scaffold bars (the wallet is not in the log).
        let rebuilt = city(wallet: ResourceBundle(wood: 30), a).applying(r.changes.map(\.change))
        #expect(rebuilt.building(a.id)?.scaffold?.gathered == r.state.building(a.id)?.scaffold?.gathered)
    }

    // MARK: stock-limited split

    @Test("a short stock is shared in proportion to worker weight and runs out")
    func stockLimited() {
        let a = scaffold(wood100, workers: 1), b = scaffold(wood100, workers: 3)    // rates 10 and 18 an hour
        let r = run(city(wallet: ResourceBundle(wood: 10), a, b), to: h(2))
        #expect(r.state.wallet[.wood] == 0)
        let ga = gathered(r, a), gb = gathered(r, b)
        #expect(abs(ga + gb - 10) < Decimal(string: "0.000000000001")!)
        #expect(abs(gb / ga - Decimal(string: "1.8")!) < Decimal(string: "0.000000000001")!)
    }

    // MARK: example E, G

    @Test("example E: one run of 8 hours equals eight runs of one hour")
    func replayEqualsLive() {
        let a = scaffold(wood100, workers: 1), b = scaffold(ResourceBundle(wood: 60, stone: 20), workers: 2)
        let start = city(wallet: ResourceBundle(wood: 30, stone: 4), a, b)
        let events = [earn(.wood, 17, at: h(0.3)), earn(.stone, 9, at: h(2.5)), earn(.wood, 40, at: h(5.25))]
        let once = run(start, events, to: h(8))
        var live = start
        var food = FoodState(lastFoodAt: t0)
        for hour in 0..<8 {
            let window = events.filter { $0.time > h(Double(hour)) && $0.time <= h(Double(hour + 1)) }
            let step = ConstructionReplay.run(live, events: window, food: food, from: h(Double(hour)), to: h(Double(hour + 1)), data: data)
            live = step.state
            food = step.food
        }
        let tolerance = Decimal(string: "0.000000000001")!
        #expect(once.state.buildings.map(\.status) == live.buildings.map(\.status))
        for type in ResourceType.allCases {
            #expect(abs(once.state.wallet[type] - live.wallet[type]) < tolerance)
            for (x, y) in zip(once.state.buildings, live.buildings) {
                #expect(abs((x.scaffold?.gathered[type] ?? 0) - (y.scaffold?.gathered[type] ?? 0)) < tolerance)
            }
        }
    }

    @Test("example G: a late event, timed before `from`, is applied at `from`")
    func lateEvent() {
        let a = scaffold(ResourceBundle(wood: 20), workers: 1)
        let r = run(city(a), [earn(.wood, 25, at: h(-5))], from: h(1), to: h(2))
        #expect(gathered(r, a) == 20)
        #expect(r.state.wallet[.wood] == 5)
        #expect(r.changes.first?.time == h(1))        // ready at `from`
        if case .ready = r.changes.first?.change {} else { Issue.record("expected .ready first") }
    }

    // MARK: food

    /// An open Hall: 2 people, a need of 1 food per hour.
    private func hall() -> PlacedBuilding { T.building("hall") }

    @Test("food ticks share the timeline: people eat as the replay passes each interval")
    func foodTicks() {
        let r = run(city(wallet: ResourceBundle(food: 10), hall()), to: h(3.5))
        #expect(r.state.wallet[.food] == 7)
        #expect(r.foodReport.eaten == 3)
        #expect(r.food.lastFoodAt == h(3))
    }

    @Test("the pull never takes the food reserve")
    func foodReservePull() {
        let need = FoodService.intervalNeed(city(hall()), data: data)
        let a = scaffold(ResourceBundle(food: 100), workers: 1)
        let start = city(wallet: ResourceBundle(food: 5), hall(), a)
        let r = run(start, to: h(0.9))             // before the first tick
        #expect(r.state.wallet[.food] >= FoodService.intervalNeed(start, data: data))
        #expect(gathered(r, a, .food) <= 5 - need + 1)
        #expect(r.state.wallet[.food] + gathered(r, a, .food) == 5)
    }

    @Test("earned food tops up the reserve before scaffolds get any")
    func foodReserveEarn() {
        let a = scaffold(ResourceBundle(food: 100), workers: 1)
        let start = city(hall(), a)
        let need = FoodService.intervalNeed(start, data: data)
        let r = run(start, [earn(.food, 10, at: t0)], to: t0)
        #expect(r.state.wallet[.food] == need)
        #expect(gathered(r, a, .food) == 10 - need)
    }

    // MARK: modes and zero-length runs

    @Test("instant mode: earned amounts go to the stockpile and nothing is pulled")
    func instantMode() {
        let a = scaffold(wood100, workers: 2)
        let r = run(city(wallet: ResourceBundle(wood: 50), a), [earn(.wood, 10, at: t0)], to: h(2), mode: .instant)
        #expect(gathered(r, a) == 0)
        #expect(r.state.wallet[.wood] == 60)
    }

    @Test("a run with to == from still applies events and changes nothing else")
    func zeroLength() {
        let a = scaffold(wood100, workers: 1)
        let r = run(city(wallet: ResourceBundle(wood: 30), a), [earn(.wood, 5, at: t0)], to: t0)
        #expect(gathered(r, a) == 5)
        #expect(r.state.wallet[.wood] == 30)
    }

    // MARK: property

    @Test("seeded random runs: stock never negative, gathered <= cost, resources in = resources out")
    func property() {
        var seed: UInt64 = 0xC0FFEE
        func next(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        let tolerance = Decimal(string: "0.000000001")!
        let types: [ResourceType] = [.wood, .stone, .gold]
        for _ in 0..<150 {
            var buildings: [PlacedBuilding] = []
            for _ in 0..<(1 + next(3)) {
                let cost = ResourceBundle(wood: Decimal(next(80)), stone: Decimal(next(40)), gold: Decimal(next(40)))
                buildings.append(scaffold(cost.isEmpty ? ResourceBundle(wood: 5) : cost, workers: next(4)))
            }
            let wallet = ResourceBundle(wood: Decimal(next(100)), stone: Decimal(next(50)), gold: Decimal(next(50)))
            let start = CityState(wallet: wallet, buildings: buildings)
            let hours = Double(next(30)) / 2
            var events: [EarnEvent] = []
            for _ in 0..<next(6) {
                events.append(earn(types[next(3)], Decimal(next(60)) / 2, at: h(Double(next(Int(hours * 2) + 1)) / 2)))
            }
            let r = run(start, events, to: h(hours))
            let earned = events.reduce(ResourceBundle.zero) { $0 + ResourceBundle([$1.resource: $1.amount]) }
            for type in types {
                #expect(r.state.wallet[type] >= 0)
                let held = r.state.buildings.reduce(Decimal(0)) { $0 + ($1.scaffold?.gathered[type] ?? 0) }
                let startHeld = Decimal(0)
                #expect(abs(wallet[type] + earned[type] - (r.state.wallet[type] + held - startHeld)) < tolerance)
                for b in r.state.buildings {
                    if let s = b.scaffold { #expect(s.gathered[type] <= s.cost[type]) }
                }
            }
        }
    }
}

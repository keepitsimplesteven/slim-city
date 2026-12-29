import Foundation
import Testing
@testable import SlimCityCore

@Suite("Scaffold status, starved badge and the food step (R12)")
struct ScaffoldStatusTests {
    private let data = T.data
    private func scaffold(workers: Int, cost: ResourceBundle = ResourceBundle(wood: 24, gold: 30),
                          gathered: ResourceBundle = .zero) -> Scaffold {
        Scaffold(target: .newBuilding, cost: cost, gathered: gathered, workers: workers)
    }

    // MARK: waiting on and ETA

    @Test("waiting on: needed resources with no stock, only when there are workers")
    func waitingOn() {
        let s = scaffold(workers: 1)
        #expect(ScaffoldStatus.waitingOn(s, stock: .zero) == [.wood, .gold])
        #expect(ScaffoldStatus.waitingOn(s, stock: ResourceBundle(wood: 1)) == [.gold])
        #expect(ScaffoldStatus.waitingOn(s, stock: ResourceBundle(wood: 1, gold: 1)).isEmpty)
        #expect(ScaffoldStatus.waitingOn(scaffold(workers: 0), stock: .zero).isEmpty)
        let woodDone = scaffold(workers: 1, gathered: ResourceBundle(wood: 24))
        #expect(ScaffoldStatus.waitingOn(woodDone, stock: ResourceBundle(wood: 0, gold: 5)).isEmpty)
    }

    @Test("ETA: hours at the pull pace when the stock covers it, else nil")
    func eta() {
        // wood pull 720 a day, gold 2400 a day (data), one worker (curve 1).
        let s = scaffold(workers: 1, cost: ResourceBundle(wood: 15, gold: 10))
        let stock = ResourceBundle(wood: 20, gold: 20)
        #expect(ScaffoldStatus.etaHours(s, stock: stock, data: data) == Decimal(string: "0.5")!)      // wood 15 / (720/24) = 0.5; gold 0.1
        #expect(ScaffoldStatus.etaHours(s, stock: ResourceBundle(wood: 14, gold: 20), data: data) == nil)
        #expect(ScaffoldStatus.etaHours(scaffold(workers: 0), stock: stock, data: data) == nil)
        let two = scaffold(workers: 2, cost: ResourceBundle(wood: 18))
        #expect(ScaffoldStatus.etaHours(two, stock: stock, data: data) == Decimal(string: "0.4")!)   // 18 / (720 x 1.5 / 24)
    }

    // MARK: starved badge

    @Test("starved: an open scaffold with workers and an empty needed stock")
    func starved() {
        let hungry = T.building("farm", status: .scaffold, scaffold: scaffold(workers: 1))
        func ids(_ b: PlacedBuilding, _ stock: ResourceBundle?) -> [String] {
            BadgeEvaluator.badges(for: b, hungry: false, stock: stock, data: data).map(\.id)
        }
        #expect(ids(hungry, .zero) == ["starved"])
        #expect(ids(hungry, ResourceBundle(wood: 1, gold: 1)).isEmpty)
        #expect(ids(hungry, nil).isEmpty)             // no stock given: never starved
        let idle = T.building("farm", status: .scaffold, scaffold: scaffold(workers: 0))
        #expect(ids(idle, .zero) == ["needsWorkers"])   // no workers shows needs workers, not starved
        let ready = T.building("farm", status: .ready, scaffold: scaffold(workers: 0))
        #expect(ids(ready, .zero) == ["ready"])
        #expect(ids(T.building("farm"), .zero).isEmpty)
    }

    @Test("all(in:) reads the stockpile from the city's wallet")
    func allUsesWallet() {
        let b = T.building("farm", status: .scaffold, scaffold: scaffold(workers: 1))
        #expect(BadgeEvaluator.all(in: CityState(buildings: [b]), hungry: false, data: data)[b.id]?.map(\.id) == ["starved"])
        let stocked = CityState(wallet: ResourceBundle(wood: 5, gold: 5), buildings: [b])
        #expect(BadgeEvaluator.all(in: stocked, hungry: false, data: data).isEmpty)
    }

    // MARK: food step

    private let t0 = Date(timeIntervalSince1970: 2_000_000)
    private func hours(_ h: Double) -> Date { t0.addingTimeInterval(h * 3600) }
    private let hall = T.building("hall")
    private func hallCity(food: Decimal) -> CityState {
        CityState(wallet: ResourceBundle(food: food), buildings: [hall])
    }

    @Test("one step eats one interval and moves lastFoodAt to its end")
    func stepOne() {
        let r = FoodService.step(interval: hours(1), state: hallCity(food: 10), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.state.wallet[.food] == 9)
        #expect(r.report.eaten == 1)
        #expect(r.report.intervals == 1)
        #expect(r.food.lastFoodAt == hours(1))
    }

    @Test("a short step starts a grace day; a paid step ends it")
    func stepGrace() {
        let short = FoodService.step(interval: hours(1), state: hallCity(food: 0), food: FoodState(lastFoodAt: t0), data: data)
        #expect(short.report.shortage && short.report.graceStarted)
        #expect(short.food.graceStartedAt == hours(1))
        let paid = FoodService.step(interval: hours(2), state: hallCity(food: 5), food: short.food, data: data)
        #expect(paid.food.graceStartedAt == nil)
    }

    @Test("consume equals the same steps one at a time")
    func consumeIsSteps() {
        let all = FoodService.consume(to: hours(4.5), state: hallCity(food: 3), food: FoodState(lastFoodAt: t0), data: data)
        var state = hallCity(food: 3)
        var food = FoodState(lastFoodAt: t0)
        for k in 1...4 {
            let one = FoodService.step(interval: hours(Double(k)), state: state, food: food, data: data)
            state = one.state
            food = one.food
        }
        #expect(all.state == state)
        #expect(all.food == food)
        #expect(all.report.eaten == 3)
    }
}

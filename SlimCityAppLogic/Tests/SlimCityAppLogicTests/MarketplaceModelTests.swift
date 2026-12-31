import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// A city with a Hall and a stockpile of exactly `gold` gold.
@MainActor
private func makeCity(gold: Decimal, store: PersistenceController? = nil, now: Date = t0) -> CityViewModel {
    let vm = CityViewModel(
        data: data, store: store, router: Router(), clock: FixedClock(now),
        defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
    vm.beginPlacement(GameData.hallID)
    vm.confirmPlacement()
    vm.setWallet(ResourceBundle(gold: gold))
    return vm
}

@MainActor
@Suite("MarketplaceModel (R2.4 to R2.7)")
struct MarketplaceModelTests {
    private func model(
        _ city: CityViewModel, store: PersistenceController? = nil, now: Date = t0
    ) -> MarketplaceModel {
        MarketplaceModel(city: city, store: store, clock: FixedClock(now), calendar: utc)
    }

    @Test("the pick is food, wood or stone; gold cannot be picked")
    func sellable() {
        let m = model(makeCity(gold: 0))
        #expect(m.sellable == [.food, .wood, .stone])
        m.pick(.stone)
        #expect(m.resource == .stone)
        m.pick(.gold)
        #expect(m.resource == .stone)
    }

    @Test("the stepper never goes below zero and Buy is off at zero")
    func stepper() {
        let m = model(makeCity(gold: 1000))
        m.setCount(1)
        m.decrement()
        m.decrement()
        #expect(m.count == 0)
        #expect(m.goldCost == 0)
        #expect(!m.canBuy)
        #expect(!m.buy())
    }

    @Test("the cost line follows the pick and the count")
    func costLine() {
        let m = model(makeCity(gold: 1000))
        m.pick(.wood)
        m.setCount(4)
        #expect(m.goldCost == 67)
        m.pick(.stone)
        #expect(m.goldCost == 167)   // ceil(4 x 500 / 12)
    }

    @Test("Buy is off when gold is short and the wallet is untouched")
    func shortGold() {
        let city = makeCity(gold: 10)
        let m = model(city)
        m.pick(.food)
        m.setCount(3)   // 15 gold
        #expect(!m.canBuy)
        #expect(!m.buy())
        #expect(city.state.wallet[.gold] == 10)
        #expect(m.boughtToday.allSatisfy { $0.amount == 0 })
    }

    @Test("a buy moves gold to the resource in the stockpile and logs it")
    func buys() {
        let city = makeCity(gold: 100)
        let m = model(city)
        m.pick(.food)
        m.setCount(4)   // 20 gold
        #expect(m.canBuy)
        #expect(m.buy())
        #expect(city.state.wallet[.gold] == Decimal(80))
        #expect(city.state.wallet[.food] == Decimal(4))
        #expect(m.log.entries == [MarketEntry(time: t0, resource: .food, amount: 4, goldSpent: 20)])
        #expect(m.boughtToday.first { $0.resource == .food }?.amount == 4)
    }

    @Test("the log and the new wallet are saved and reload")
    func saves() throws {
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(gold: 100, store: store)
        let m = model(city, store: store)
        m.setCount(2)
        m.buy()
        #expect(try store.loadCity()?.state.wallet[.gold] == Decimal(90))
        let reloaded = model(city, store: store)
        #expect(reloaded.log == m.log)
    }

    @Test("old entries are pruned and bought-today counts only today")
    func prunes() throws {
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(gold: 1000, store: store)
        let m = model(city, store: store)
        m.setCount(1)
        m.buy()
        let later = t0.addingTimeInterval(8 * 86_400)
        let next = model(city, store: store, now: later)
        #expect(next.boughtToday.allSatisfy { $0.amount == 0 })
        next.buy()
        #expect(next.log.entries.count == 1)
        #expect(next.log.entries.first?.time == later)
    }

    @Test("the marketplace is registered, and deleting its record erases it")
    func registryAndDelete() throws {
        #expect(FeatureRegistry.isRegistered("marketplace"))
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(gold: 100, store: store)
        let m = model(city, store: store)
        m.buy()
        #expect(try store.loadFeature("marketplace") != nil)
        try store.deleteFeature("marketplace")
        #expect(try model(city, store: store).log.entries.isEmpty)
    }
}

/// The all-plains data with the Market open from Hall level 1, so a test can build one.
private func dataWithOpenMarket(file: StaticString = #filePath) throws -> GameData {
    let url = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("SlimCityCore/Sources/SlimCityCore/Resources/game-data.json")
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var buildings = try #require(json["buildings"] as? [[String: Any]])
    let i = try #require(buildings.firstIndex { $0["id"] as? String == "market" })
    buildings[i]["unlockLevel"] = 1
    json["buildings"] = buildings
    var terrain = try #require(json["terrain"] as? [String: Any])
    let side = try #require((terrain["rows"] as? [String])?.count)
    terrain["rows"] = Array(repeating: String(repeating: "P", count: side), count: side)
    json["terrain"] = terrain
    return try GameData.decode(JSONSerialization.data(withJSONObject: json))
}

@MainActor
@Suite("Marketplace building lifecycle (R1.2, R1.4)")
struct MarketplaceBuildingTests {
    @Test("deleting the Marketplace building erases its record")
    func deleteErases() throws {
        let data = try dataWithOpenMarket()
        let store = try PersistenceController(inMemory: true)
        let vm = CityViewModel(
            data: data, store: store, router: Router(), clock: FixedClock(t0),
            defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        vm.setWallet(ResourceBundle(food: 500, wood: 500, stone: 500, gold: 500))
        vm.beginPlacement("market")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        let market = try #require(vm.state.buildings.first { $0.definitionID == "market" })

        let model = MarketplaceModel(city: vm, store: store, clock: FixedClock(t0), calendar: utc)
        model.buy()
        #expect(try store.loadFeature("marketplace") != nil)

        vm.beginEdit(market.id)
        vm.requestDelete()
        vm.confirmDelete()
        #expect(vm.state.building(market.id) == nil)
        #expect(try store.loadFeature("marketplace") == nil)
    }
}

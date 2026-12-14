import Foundation
import Testing
import SlimCityCore
@testable import SlimCityPersistence

enum Sample {
    static let t0 = Date(timeIntervalSince1970: 1_000_000)

    static func city() -> CityState { cached }

    private static let cached: CityState = {
        let scaffold = Scaffold(
            target: .upgrade("farm.1"), cost: ResourceBundle(wood: 24, gold: 20),
            gathered: ResourceBundle(wood: Decimal(string: "7.25")!), workers: 2, ready: false)
        let farm = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: -3, row: 2), rotation: 3, status: .open,
            upgradesOwned: ["farm.1"], costPaid: ResourceBundle(wood: 24, gold: 30), scaffold: scaffold, stationed: 2)
        let hall = PlacedBuilding(
            definitionID: "hall", anchor: GridPosition(column: -1, row: -1), status: .ready)
        let house = PlacedBuilding(
            definitionID: "house", anchor: GridPosition(column: 4, row: 4), status: .scaffold,
            costPaid: ResourceBundle(wood: 15, gold: 50),
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 15, gold: 50)))
        return CityState(
            wallet: ResourceBundle(food: Decimal(string: "60.5")!, wood: Decimal(string: "0.1")!, stone: 3, gold: 9),
            buildings: [farm, hall, house])
    }()

    static func snapshot() -> CitySnapshot {
        CitySnapshot(
            schemaVersion: 1, state: city(), trackingStartedAt: t0, lastSyncAt: t0.addingTimeInterval(60),
            food: FoodState(lastFoodAt: t0.addingTimeInterval(120), graceStartedAt: t0.addingTimeInterval(30)))
    }
}

@Suite("Snapshot mapping")
struct SnapshotMappingTests {
    @Test("a city maps to the stored model and back, equal, in saved order")
    func cityRoundTrip() throws {
        let stored = StoredCity()
        try stored.apply(Sample.snapshot())
        #expect(try stored.snapshot() == Sample.snapshot())
    }

    @Test("building order survives even if rows come back shuffled")
    func order() throws {
        let stored = StoredCity()
        try stored.apply(Sample.snapshot())
        stored.buildings?.reverse()
        #expect(try stored.snapshot().state.buildings.map(\.definitionID) == ["farm", "hall", "house"])
    }

    @Test("a city with no food walk and no tracking start maps back with nils")
    func optionals() throws {
        let bare = CitySnapshot(schemaVersion: 1, state: CityState())
        let stored = StoredCity()
        try stored.apply(bare)
        #expect(try stored.snapshot() == bare)
    }

    @Test("a grace day with no start maps with the food state kept")
    func foodNoGrace() throws {
        var s = Sample.snapshot()
        s.food = FoodState(lastFoodAt: Sample.t0)
        let stored = StoredCity()
        try stored.apply(s)
        #expect(try stored.snapshot().food == FoodState(lastFoodAt: Sample.t0, graceStartedAt: nil))
    }

    @Test("paid progress and goals map to rows and back, including goal-only days")
    func paidRows() {
        let day = DayKey(year: 2026, month: 3, day: 15)
        let paid = PaidProgress(
            paid: [PaidKey(source: .move, day: day): Decimal(string: "0.55")!],
            goals: [PaidKey(source: .move, day: day): 100, PaidKey(source: .steps, day: day): 10_000])
        #expect(PaidProgress(rows: paid.rows) == paid)
        let stored = StoredPaidProgress()
        stored.apply(paid.rows.first { $0.key.source == .steps }!)
        #expect(stored.row() == paid.rows.first { $0.key.source == .steps })
    }

    @Test("every state change has a kind name")
    func kinds() {
        let id = UUID()
        let changes: [StateChange] = [
            .placed(T0.farm), .upgradeStarted(id: id, node: "n", cost: .zero), .ready(id: id), .opened(id: id),
            .moved(id: id, anchor: GridPosition(column: 0, row: 0)),
            .rotated(id: id, rotation: 1, anchor: GridPosition(column: 0, row: 0)),
            .deleted(id: id), .cancelled(id: id), .stationedChanged(id: id, count: 1), .workersChanged(id: id, count: 1),
        ]
        #expect(Set(changes.map(\.kind)).count == changes.count)
    }
}

enum T0 {
    static let farm = PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .open)
}

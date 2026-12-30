import Foundation
import Testing
@testable import SlimCityCore

/// R4 (roads) and R11 (finished buildings open on their own).
@Suite("Roads and automatic opening (R4, R11)")
struct RoadTests {
    private let data = T.data

    /// A level 2 city with the Hall at (-1,-1) and some wood.
    private func city(wood: Decimal = 100, level: Int = 2) -> CityState {
        var hall = T.building("hall", at: GridPosition(column: -1, row: -1))
        hall.upgradesOwned = level >= 2 ? ["hall.2"] : []
        return CityState(wallet: ResourceBundle(wood: wood), buildings: [hall])
    }

    private func placeRoad(_ column: Int, _ row: Int, in state: CityState, mode: ConstructionMode = .timed) throws -> ConstructionResult {
        try ConstructionEngine.place("road", anchor: GridPosition(column: column, row: row), in: state, data: data, mode: mode)
    }

    @Test("a road is paid from the stockpile at placement and is open at once, in timed mode")
    func placeRoad() throws {
        let r = try placeRoad(3, 0, in: city())
        guard case .placed(let road) = r.changes[0] else { Issue.record("not placed"); return }
        #expect(road.status == .open)
        #expect(road.scaffold == nil)
        #expect(road.costPaid == ResourceBundle(wood: 3))
        #expect(r.state.wallet == ResourceBundle(wood: 97))
        #expect(Placement.openScaffolds(in: r.state) == 0)
    }

    @Test("a road does not count against the open scaffold cap, and is not blocked by it")
    func ignoresCap() throws {
        var s = city()
        for (c, r) in [(-4, 3), (-2, 3), (0, 3)] {
            s.buildings.append(T.building("house", at: GridPosition(column: c, row: r), status: .scaffold,
                                          scaffold: Scaffold(target: .newBuilding, cost: .zero)))
        }
        #expect(throws: PlacementError.tooManyScaffolds) {
            try ConstructionEngine.place("house", anchor: GridPosition(column: 3, row: 3), in: s, data: data)
        }
        let r = try placeRoad(3, 0, in: s)
        #expect(r.state.buildings.count == 5)
    }

    @Test("without enough wood a road is refused and nothing changes")
    func notEnough() {
        #expect(throws: PlacementError.notEnoughResources) { try placeRoad(3, 0, in: city(wood: 2)) }
    }

    @Test("a road is locked until Hall level 2")
    func locked() {
        #expect(throws: PlacementError.locked(level: 2)) { try placeRoad(3, 0, in: city(level: 1)) }
    }

    @Test("the price is 3 wood x 1.1 per copy owned")
    func price() throws {
        let road = try #require(data.catalog.definition(for: "road"))
        var s = city(wood: 10_000)
        func cost() -> ResourceBundle { Pricing.cost(of: road, in: s, data: data) }
        #expect(cost() == ResourceBundle(wood: 3))
        for i in 0..<19 { s = try placeRoad(-6 + i % 12, 3 + i / 12, in: s).state }
        // 19 owned: the 20th costs 3 x 1.1^19 = about 18.35.
        let twentieth = cost()[.wood]
        #expect(twentieth > Decimal(string: "18.3")! && twentieth < Decimal(string: "18.4")!)
    }

    @Test("the tenth road costs about 7 wood")
    func tenth() throws {
        let road = try #require(data.catalog.definition(for: "road"))
        var s = city(wood: 10_000)
        for i in 0..<9 { s = try placeRoad(-6 + i, 3, in: s).state }
        let tenth = Pricing.cost(of: road, in: s, data: data)[.wood]
        #expect(tenth > Decimal(string: "7.0")! && tenth < Decimal(string: "7.1")!)
    }

    @Test("deleting a road refunds what that copy cost, and the next road costs one step less")
    func deleteRefund() throws {
        let road = try #require(data.catalog.definition(for: "road"))
        var s = city(wood: 1000)
        var ids: [UUID] = []
        for i in 0..<3 {
            let r = try placeRoad(3 + i, 4, in: s)
            guard case .placed(let b) = r.changes[0] else { return }
            ids.append(b.id)
            s = r.state
        }
        let beforeNext = Pricing.cost(of: road, in: s, data: data)
        let wallet = s.wallet
        let paidForSecond = try #require(s.building(ids[1])?.costPaid)
        let r = try ConstructionEngine.delete(ids[1], in: s, data: data)
        #expect(r.state.wallet == wallet + paidForSecond)
        #expect(Pricing.cost(of: road, in: r.state, data: data)[.wood] < beforeNext[.wood])
    }

    @Test("a road can be moved for free")
    func move() throws {
        let r = try placeRoad(3, 4, in: city())
        guard case .placed(let b) = r.changes[0] else { return }
        let wallet = r.state.wallet
        let moved = try ConstructionEngine.move(b.id, to: GridPosition(column: 4, row: 4), in: r.state, data: data)
        #expect(moved.state.wallet == wallet)
        #expect(moved.state.building(b.id)?.anchor == GridPosition(column: 4, row: 4))
    }

    @Test("a finished building works with 0 workers: its flat effects count and per-person ones do not")
    func zeroWorkers() throws {
        var s = city()
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0), status: .scaffold,
                              scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 1), gathered: .zero, workers: 0))
        s.buildings.append(farm)
        // The stockpile fills the scaffold; the replay opens it.
        let fed = s.applying([.pulled(id: farm.id, amount: ResourceBundle(wood: 1)), .ready(id: farm.id)])
        let b = try #require(fed.building(farm.id))
        #expect(b.status == .open && b.scaffold == nil && b.stationed == 0)
        let layout = CityLayout.make(fed, data: data)
        #expect(EffectsEngine.adds(target: "food", in: fed, catalog: data.catalog, layout: layout) == 10)
        #expect(EffectsEngine.multiplierParts(target: "food", in: fed, catalog: data.catalog, layout: layout).perPerson == 1)
    }

    @Test("an upgrade still waits for the tap")
    func upgradeStillTaps() throws {
        var s = city()
        var farm = T.building("farm", at: GridPosition(column: 3, row: 0))
        farm.scaffold = Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 1))
        s.buildings.append(farm)
        s.apply(.ready(id: farm.id))
        #expect(s.building(farm.id)?.scaffold?.ready == true)
        #expect(s.building(farm.id)?.upgradesOwned == [])
        let opened = try ConstructionEngine.open(farm.id, in: s).state
        #expect(opened.building(farm.id)?.upgradesOwned == ["farm.1"])
    }
}

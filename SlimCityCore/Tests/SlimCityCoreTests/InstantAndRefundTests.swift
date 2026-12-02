import Foundation
import Testing
@testable import SlimCityCore

@Suite("Instant mode, refunds and pulled/earned changes (R8, R9)")
struct InstantAndRefundTests {
    private let data = T.data

    private func base(_ wallet: ResourceBundle) -> CityState {
        CityState(wallet: wallet, buildings: [
            T.building("hall", at: GridPosition(column: -4, row: -4)),
            T.building("house", at: GridPosition(column: 0, row: -4)),
        ])
    }
    private let at = GridPosition(column: 0, row: 0)
    private func placed(_ r: ConstructionResult) -> PlacedBuilding {
        guard case .placed(let b) = r.changes[0] else { fatalError() }
        return b
    }

    // MARK: instant mode (example D)

    @Test("instant place takes the cost, the building is ready, no workers needed")
    func instantPlace() throws {
        // farm costs 24 wood, 30 gold
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(ResourceBundle(wood: 120, gold: 40)), data: data, mode: .instant)
        let b = placed(r)
        #expect(b.status == .ready)
        #expect(b.costPaid == ResourceBundle(wood: 24, gold: 30))
        #expect(b.scaffold?.gathered == b.scaffold?.cost)
        #expect(b.scaffold?.workers == 0)
        #expect(r.state.wallet == ResourceBundle(wood: 96, gold: 10))
        let opened = try ConstructionEngine.open(b.id, in: r.state)
        #expect(opened.state.building(b.id)?.status == .open)
    }

    @Test("instant place with a short wallet throws")
    func instantShort() {
        let s = base(ResourceBundle(wood: 24, gold: 29))
        #expect(throws: PlacementError.notEnoughResources) {
            try ConstructionEngine.place("farm", anchor: at, in: s, data: data, mode: .instant)
        }
    }

    @Test("the scaffold cap does not apply in instant mode")
    func instantNoCap() throws {
        var s = base(ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000))
        for (c, r) in [(-4, 0), (-2, 0), (-4, 2)] {
            s.buildings.append(T.building("house", at: GridPosition(column: c, row: r), status: .scaffold,
                                          scaffold: Scaffold(target: .newBuilding, cost: .zero)))
        }
        #expect(throws: PlacementError.tooManyScaffolds) {
            try ConstructionEngine.place("farm", anchor: at, in: s, data: data)
        }
        let r = try ConstructionEngine.place("farm", anchor: at, in: s, data: data, mode: .instant)
        #expect(placed(r).status == .ready)
    }

    @Test("instant upgrade takes the cost and the scaffold is ready; a short wallet throws")
    func instantUpgrade() throws {
        var s = base(ResourceBundle(wood: 100, gold: 100))
        s.buildings.append(T.building("farm", at: at, stationed: 1))
        let farm = s.buildings[2].id
        let r = try ConstructionEngine.startUpgrade(farm, in: s, data: data, mode: .instant)
        #expect(r.state.wallet == ResourceBundle(wood: 76, gold: 80))
        let scaffold = try #require(r.state.building(farm)?.scaffold)
        #expect(scaffold.ready)
        #expect(scaffold.gathered == scaffold.cost)
        #expect(r.state.building(farm)?.status == .open)
        let done = try ConstructionEngine.open(farm, in: r.state)
        #expect(done.state.building(farm)?.upgradesOwned == ["farm.1"])
        #expect(done.state.building(farm)?.costPaid == ResourceBundle(wood: 24, gold: 20))
        var poor = s
        poor.wallet = ResourceBundle(wood: 23, gold: 100)
        #expect(throws: PlacementError.notEnoughResources) {
            try ConstructionEngine.startUpgrade(farm, in: poor, data: data, mode: .instant)
        }
    }

    @Test("timed upgrade is free")
    func timedUpgrade() throws {
        var s = base(.zero)
        s.buildings.append(T.building("farm", at: at, stationed: 1))
        let id = s.buildings[2].id
        let r = try ConstructionEngine.startUpgrade(id, in: s, data: data)
        #expect(r.state.wallet == .zero)
        #expect(r.state.building(id)?.scaffold?.gathered == .zero)
    }

    // MARK: refunds (R8)

    @Test("finishing a build sets costPaid to the cost")
    func finishSetsCostPaid() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        #expect(r.state.building(id)?.costPaid == .zero)
        let s = try ConstructionEngine.markReady(id, in: r.state).state
        #expect(s.building(id)?.costPaid == ResourceBundle(wood: 24, gold: 30))
    }

    @Test("cancel refunds gathered, not the cost")
    func cancelRefund() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        let s = r.state.applying([.earned(id: id, amount: ResourceBundle(wood: 7)), .pulled(id: id, amount: ResourceBundle(gold: 3))])
        let c = try ConstructionEngine.cancel(id, in: s)
        #expect(c.state.wallet == ResourceBundle(wood: 7, gold: 3))
        #expect(c.state.building(id) == nil)
    }

    @Test("delete of a finished building refunds costPaid once")
    func deleteFinished() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        var s = try ConstructionEngine.markReady(id, in: r.state).state
        let ready = try ConstructionEngine.delete(id, in: s, data: data)
        #expect(ready.state.wallet == ResourceBundle(wood: 24, gold: 30))
        s = try ConstructionEngine.open(id, in: s).state
        let open = try ConstructionEngine.delete(id, in: s, data: data)
        #expect(open.state.wallet == ResourceBundle(wood: 24, gold: 30))
    }

    @Test("delete of a scaffold in progress refunds gathered")
    func deleteScaffold() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        let s = r.state.applying([.pulled(id: id, amount: ResourceBundle(wood: 10))])
        let d = try ConstructionEngine.delete(id, in: s, data: data)
        #expect(d.state.wallet == ResourceBundle(wood: 10))
    }

    @Test("delete of an upgrade in progress refunds costPaid plus gathered")
    func deleteUpgrade() throws {
        var s = base(.zero)
        var farm = T.building("farm", at: at)
        farm.costPaid = ResourceBundle(wood: 24, gold: 30)
        s.buildings.append(farm)
        s = try ConstructionEngine.startUpgrade(farm.id, in: s, data: data).state
        s = s.applying([.earned(id: farm.id, amount: ResourceBundle(wood: 5))])
        let d = try ConstructionEngine.delete(farm.id, in: s, data: data)
        #expect(d.state.wallet == ResourceBundle(wood: 29, gold: 30))
    }

    // MARK: pulled and earned

    @Test("pulled and earned add to gathered, clamped to the cost")
    func pulledEarned() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        var s = r.state.applying([.pulled(id: id, amount: ResourceBundle(wood: 20))])
        #expect(s.building(id)?.scaffold?.gathered == ResourceBundle(wood: 20))
        s = s.applying([.earned(id: id, amount: ResourceBundle(wood: 20, gold: 5))])
        #expect(s.building(id)?.scaffold?.gathered == ResourceBundle(wood: 24, gold: 5))
        #expect(s.wallet == .zero)
        let before = s
        s.apply(.pulled(id: UUID(), amount: ResourceBundle(wood: 1)))   // unknown id is ignored
        #expect(s == before)
    }

    @Test("applying a change list twice from the same baseline gives equal states")
    func repeatable() throws {
        let r = try ConstructionEngine.place("farm", anchor: at, in: base(.zero), data: data)
        let id = placed(r).id
        let changes: [StateChange] = [
            r.changes[0],
            .pulled(id: id, amount: ResourceBundle(wood: 10)), .earned(id: id, amount: ResourceBundle(gold: 8)),
            .workersChanged(id: id, count: 1), .ready(id: id),
        ]
        let start = base(.zero)
        #expect(start.applying(changes) == start.applying(changes))
    }

    @Test("old encoded logs still decode, and the new cases round-trip")
    func oldLogDecodes() throws {
        let id = UUID()
        let old = """
        [{"time":1000,"change":{"workersChanged":{"id":"\(id.uuidString)","count":2}}},
         {"time":1001,"change":{"cancelled":{"id":"\(id.uuidString)"}}}]
        """
        let list = try JSONDecoder().decode([TimedChange].self, from: Data(old.utf8))
        #expect(list.map(\.change) == [.workersChanged(id: id, count: 2), .cancelled(id: id)])
        let new: [StateChange] = [.pulled(id: id, amount: ResourceBundle(wood: 3)), .earned(id: id, amount: ResourceBundle(gold: 1))]
        let back = try JSONDecoder().decode([StateChange].self, from: JSONEncoder().encode(new))
        #expect(back == new)
    }
}

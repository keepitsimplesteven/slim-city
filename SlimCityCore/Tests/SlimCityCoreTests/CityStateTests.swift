import Foundation
import Testing
@testable import SlimCityCore

@Suite("CityState.apply")
struct CityStateTests {
    private let cost = ResourceBundle(wood: 24, gold: 30)

    private func newFarm() -> PlacedBuilding {
        T.building("farm", status: .scaffold, scaffold: Scaffold(target: .newBuilding, cost: cost))
    }

    @Test("placed adds the building")
    func placed() {
        var s = CityState()
        let b = newFarm()
        s.apply(.placed(b))
        #expect(s.building(b.id) == b)
    }

    @Test("a new building goes scaffold, then open on its own (R11)")
    func newBuildingLifecycle() {
        var s = CityState()
        let b = newFarm()
        s.apply(.placed(b))
        s.apply(.workersChanged(id: b.id, count: 2))
        #expect(s.building(b.id)?.scaffold?.workers == 2)
        s.apply(.ready(id: b.id))
        #expect(s.building(b.id)?.status == .open)
        #expect(s.building(b.id)?.scaffold == nil)
        #expect(s.building(b.id)?.costPaid == ResourceBundle(wood: 24, gold: 30))
        s.apply(.opened(id: b.id))                  // nothing left to open
        #expect(s.building(b.id)?.status == .open)
    }

    @Test("an upgrade keeps the building open and adds its node when opened")
    func upgradeLifecycle() {
        var s = CityState()
        let b = T.building("farm")
        s.apply(.placed(b))
        s.apply(.upgradeStarted(id: b.id, node: "farm.1", cost: ResourceBundle(wood: 24, gold: 20)))
        #expect(s.building(b.id)?.status == .open)
        #expect(s.building(b.id)?.scaffold?.target == .upgrade("farm.1"))
        s.apply(.ready(id: b.id))
        #expect(s.building(b.id)?.status == .open)
        #expect(s.building(b.id)?.scaffold?.ready == true)
        s.apply(.opened(id: b.id))
        #expect(s.building(b.id)?.upgradesOwned == ["farm.1"])
        #expect(s.building(b.id)?.costPaid == ResourceBundle(wood: 24, gold: 20))
        #expect(s.building(b.id)?.scaffold == nil)
    }

    @Test("cancel removes a new building and only clears an upgrade scaffold")
    func cancel() {
        var s = CityState()
        let scaffoldFarm = newFarm()
        let openFarm = T.building("farm")
        s.apply(.placed(scaffoldFarm))
        s.apply(.placed(openFarm))
        s.apply(.upgradeStarted(id: openFarm.id, node: "farm.1", cost: cost))
        s.apply(.cancelled(id: scaffoldFarm.id))
        s.apply(.cancelled(id: openFarm.id))
        #expect(s.building(scaffoldFarm.id) == nil)
        #expect(s.building(openFarm.id)?.scaffold == nil)
        #expect(s.building(openFarm.id)?.status == .open)
    }

    @Test("move, rotate, stationed and delete")
    func moveRotateStationDelete() {
        var s = CityState()
        let b = T.building("farm")
        s.apply(.placed(b))
        s.apply(.moved(id: b.id, anchor: GridPosition(column: 2, row: -1)))
        #expect(s.building(b.id)?.anchor == GridPosition(column: 2, row: -1))
        s.apply(.rotated(id: b.id, rotation: 5, anchor: GridPosition(column: 1, row: 1)))
        #expect(s.building(b.id)?.rotation == 1)
        #expect(s.building(b.id)?.anchor == GridPosition(column: 1, row: 1))
        s.apply(.stationedChanged(id: b.id, count: 2))
        #expect(s.building(b.id)?.stationed == 2)
        s.apply(.deleted(id: b.id))
        #expect(s.buildings.isEmpty)
    }

    @Test("a change for a missing id is ignored")
    func missingID() {
        var s = CityState(buildings: [T.building("farm")])
        let before = s
        let ghost = UUID()
        let changes: [StateChange] = [
            .opened(id: ghost), .ready(id: ghost), .deleted(id: ghost), .cancelled(id: ghost),
            .moved(id: ghost, anchor: GridPosition(column: 0, row: 0)),
            .stationedChanged(id: ghost, count: 1), .workersChanged(id: ghost, count: 1),
        ]
        for change in changes { s.apply(change) }
        #expect(s == before)
    }

    @Test("apply never touches the wallet")
    func walletUntouched() {
        var s = CityState(wallet: ResourceBundle(wood: 5))
        s.apply(.placed(newFarm()))
        #expect(s.wallet == ResourceBundle(wood: 5))
    }

    @Test("the same change list from the same baseline gives equal states")
    func deterministic() {
        let b = newFarm()
        let changes: [StateChange] = [
            .placed(b), .workersChanged(id: b.id, count: 1), .ready(id: b.id), .opened(id: b.id),
            .stationedChanged(id: b.id, count: 2),
            .upgradeStarted(id: b.id, node: "farm.1", cost: cost),
        ]
        let baseline = CityState(wallet: ResourceBundle(wood: 1))
        #expect(baseline.applying(changes) == baseline.applying(changes))
    }

    @Test("hallLevel is 0 with no Hall, else 1 plus opened Hall upgrades")
    func hallLevel() {
        #expect(CityState().hallLevel == 0)
        #expect(T.state(T.building("hall", status: .ready)).hallLevel == 1)
        #expect(T.state(T.building("hall", upgrades: ["hall.2", "hall.3"])).hallLevel == 3)
    }

    @Test("a timed change encodes and decodes")
    func timedCodable() throws {
        let t = TimedChange(time: Date(timeIntervalSince1970: 100), change: .placed(newFarm()))
        let back = try JSONDecoder().decode(TimedChange.self, from: JSONEncoder().encode(t))
        #expect(back == t)
    }
}

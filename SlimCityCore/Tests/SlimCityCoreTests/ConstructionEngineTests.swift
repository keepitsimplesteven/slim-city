import Foundation
import Testing
@testable import SlimCityCore

@Suite("ConstructionEngine")
struct ConstructionEngineTests {
    private let data = T.data
    private let rich = ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000)

    /// An open Hall plus a house, so there are 4 people and a cap of 1.
    private func base(wallet: ResourceBundle? = nil) -> CityState {
        CityState(wallet: wallet ?? rich, buildings: [
            T.building("hall", at: GridPosition(column: -4, row: -4)),
            T.building("house", at: GridPosition(column: 0, row: -4)),
        ])
    }
    private func place(_ id: String, _ c: Int, _ r: Int, in s: CityState, rotation: Int = 0) throws -> (CityState, UUID) {
        let res = try ConstructionEngine.place(id, anchor: GridPosition(column: c, row: r), rotation: rotation, in: s, data: data)
        guard case .placed(let b) = res.changes[0] else { fatalError() }
        return (res.state, b.id)
    }
    private func gather(_ s: CityState, _ id: UUID, _ b: ResourceBundle) -> CityState {
        var s = s
        let i = s.buildings.firstIndex { $0.id == id }!
        s.buildings[i].scaffold?.gathered = b
        return s
    }

    // MARK: place, cancel (arrows of the D5 diagram)

    @Test("place is free and creates a scaffold with the cost recorded")
    func place() throws {
        let (s, id) = try self.place("farm", 0, 0, in: base(wallet: ResourceBundle(wood: 30, gold: 30)))
        let b = try #require(s.building(id))
        #expect(b.status == .scaffold)
        #expect(b.scaffold?.cost == ResourceBundle(wood: 24, gold: 30))
        #expect(b.costPaid == .zero)
        #expect(b.scaffold?.gathered == .zero)
        #expect(s.wallet == ResourceBundle(wood: 30, gold: 30))
    }

    @Test("timed place needs no wallet at all")
    func placeEmptyWallet() throws {
        let (s, id) = try self.place("farm", 0, 0, in: base(wallet: .zero))
        #expect(s.building(id)?.status == .scaffold)
        #expect(s.wallet == .zero)
    }

    @Test("a ready Hall start is free and has no scaffold")
    func readyHall() throws {
        let res = try ConstructionEngine.place(
            "hall", anchor: GridPosition(column: -1, row: -1), in: CityState(wallet: ResourceBundle(wood: 30, gold: 100)),
            data: data, ready: true)
        let hall = try #require(res.state.buildings.first)
        #expect(hall.status == .ready)
        #expect(hall.scaffold == nil)
        #expect(res.state.wallet == ResourceBundle(wood: 30, gold: 100))
        #expect(res.state.hallLevel == 1)
    }

    @Test("scaffold -> cancel refunds what was gathered and the building goes")
    func cancelScaffold() throws {
        let (s, id) = try place("farm", 0, 0, in: base())
        let walletAfterPlace = s.wallet
        let r = try ConstructionEngine.cancel(id, in: gather(s, id, ResourceBundle(wood: 10)))
        #expect(r.state.building(id) == nil)
        #expect(r.state.wallet == walletAfterPlace + ResourceBundle(wood: 10))
        #expect(r.changes == [.cancelled(id: id)])
    }

    @Test("scaffold -> ready -> open")
    func readyThenOpen() throws {
        var (s, id) = try place("farm", 0, 0, in: base())
        s = try ConstructionEngine.addWorker(id, in: s, data: data).state
        s = try ConstructionEngine.markReady(id, in: s).state
        #expect(s.building(id)?.status == .ready)
        #expect(s.building(id)?.scaffold?.workers == 0)
        #expect(EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty) == 0)
        s = try ConstructionEngine.open(id, in: s).state
        #expect(s.building(id)?.status == .open)
        #expect(s.building(id)?.scaffold == nil)
        #expect(EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty) == 10)
    }

    @Test("ready -> cancel refunds; ready -> delete refunds")
    func readyCancelDelete() throws {
        var (s, id) = try place("farm", 0, 0, in: base())
        s = try ConstructionEngine.markReady(id, in: s).state
        let wallet = s.wallet
        let cancelled = try ConstructionEngine.cancel(id, in: s)
        #expect(cancelled.state.wallet == wallet + ResourceBundle(wood: 24, gold: 30))
        let deleted = try ConstructionEngine.delete(id, in: s, data: data)
        #expect(deleted.state.wallet == wallet + ResourceBundle(wood: 24, gold: 30))
        #expect(deleted.state.building(id) == nil)
    }

    @Test("open and ready refuse on the wrong status")
    func wrongStatus() throws {
        let (s, id) = try place("farm", 0, 0, in: base())
        #expect(throws: PlacementError.wrongStatus) { try ConstructionEngine.open(id, in: s) }
        let city = base()
        let open = city.buildings[0].id
        #expect(throws: PlacementError.wrongStatus) { try ConstructionEngine.markReady(open, in: city) }
        #expect(throws: PlacementError.wrongStatus) { try ConstructionEngine.cancel(open, in: city) }
        #expect(throws: PlacementError.notFound) { try ConstructionEngine.open(UUID(), in: s) }
    }

    // MARK: delete

    @Test("delete refunds the copy and every open upgrade, and erases it")
    func deleteRefund() throws {
        var s = base(wallet: .zero)
        var farm = T.building("farm", at: GridPosition(column: 0, row: 0), upgrades: ["farm.1"])
        farm.costPaid = ResourceBundle(wood: 48, gold: 50)
        s.buildings.append(farm)
        let r = try ConstructionEngine.delete(farm.id, in: s, data: data)
        #expect(r.state.wallet == ResourceBundle(wood: 48, gold: 50))
        #expect(r.state.building(farm.id) == nil)
    }

    @Test("delete during an upgrade also refunds the upgrade scaffold")
    func deleteDuringUpgrade() throws {
        var s = base(wallet: .zero)
        var farm = T.building("farm", at: GridPosition(column: 0, row: 0))
        farm.costPaid = ResourceBundle(wood: 24, gold: 30)
        farm.scaffold = Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 24, gold: 20))
        s.buildings.append(farm)
        farm.scaffold?.gathered = ResourceBundle(wood: 10, gold: 5)
        s.buildings[s.buildings.count - 1] = farm
        let r = try ConstructionEngine.delete(farm.id, in: s, data: data)
        #expect(r.state.wallet == ResourceBundle(wood: 34, gold: 35))   // costPaid + gathered
    }

    @Test("the Hall cannot be deleted")
    func hallNotDeletable() {
        let s = base()
        #expect(throws: PlacementError.hallNotDeletable) {
            try ConstructionEngine.delete(s.buildings[0].id, in: s, data: data)
        }
    }

    @Test("deleting a house frees the most recent assignments")
    func deleteHouseShrinks() throws {
        var s = base()          // hall 1 + house 2 + base 1 = 4 people
        var farm = T.building("farm", at: GridPosition(column: 0, row: 0), stationed: 3)
        farm.costPaid = .zero
        s.buildings.append(farm)
        #expect(People.summary(s, data: data).total == 4)
        let r = try ConstructionEngine.delete(s.buildings[1].id, in: s, data: data)  // 2 people vanish
        #expect(People.summary(r.state, data: data).total == 2)
        #expect(r.state.building(farm.id)?.stationed == 2)
        #expect(r.changes.contains(.stationedChanged(id: farm.id, count: 2)))
    }

    // MARK: upgrades keep the building running

    private func upgradeBase() -> (CityState, UUID) {
        var s = base()
        s.buildings.append(T.building("farm", at: GridPosition(column: 0, row: 0), stationed: 1))
        s.buildings.append(T.building("mill", at: GridPosition(column: 4, row: 0)))
        s.buildings[3].status = .open
        return (s, s.buildings[2].id)
    }

    @Test("an upgrade keeps the building open, producing and staffed until opened")
    func upgradeKeepsRunning() throws {
        var (s, farm) = upgradeBase()
        let before = EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty)
        let r = try ConstructionEngine.startUpgrade(farm, in: s, data: data)
        s = r.state
        #expect(s.building(farm)?.status == .open)
        #expect(s.building(farm)?.stationed == 1)
        #expect(s.building(farm)?.scaffold?.target == .upgrade("farm.1"))
        #expect(s.wallet == rich)
        #expect(EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty) == before)
        // ready: still old effects, "!" flag set
        s = try ConstructionEngine.markReady(farm, in: s).state
        #expect(s.building(farm)?.scaffold?.ready == true)
        #expect(EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty) == before)
        // open: new effects start
        s = try ConstructionEngine.open(farm, in: s).state
        #expect(s.building(farm)?.upgradesOwned == ["farm.1"])
        #expect(s.building(farm)?.scaffold == nil)
        #expect(EffectsEngine.total(.food, in: s, catalog: data.catalog, layout: .empty) == 12)  // 10 x 1.2
    }

    @Test("cancelling an upgrade refunds what was gathered and leaves the building as it was")
    func cancelUpgrade() throws {
        let (s0, farm) = upgradeBase()
        var s = try ConstructionEngine.startUpgrade(farm, in: s0, data: data).state
        s = gather(s, farm, ResourceBundle(wood: 5))
        let r = try ConstructionEngine.cancel(farm, in: s)
        var expected = s0
        expected.wallet = s0.wallet + ResourceBundle(wood: 5)
        #expect(r.state == expected)
    }

    @Test("a second upgrade cannot start while one runs")
    func oneUpgrade() throws {
        let (s0, farm) = upgradeBase()
        let s = try ConstructionEngine.startUpgrade(farm, in: s0, data: data).state
        #expect(throws: PlacementError.upgradeInProgress) {
            try ConstructionEngine.startUpgrade(farm, in: s, data: data)
        }
    }

    @Test("the Hall upgrades one level at a time and its top level has none")
    func hallChain() throws {
        var s = base()
        s.buildings.append(T.building("farm", at: GridPosition(column: 0, row: 0)))
        let hall = s.buildings[0].id
        s = try ConstructionEngine.startUpgrade(hall, in: s, data: data).state
        #expect(s.building(hall)?.scaffold?.target == .upgrade("hall.2"))
        s = try ConstructionEngine.markReady(hall, in: s).state
        s = try ConstructionEngine.open(hall, in: s).state
        #expect(s.hallLevel == 2)
        s.buildings[0].upgradesOwned = ["hall.2", "hall.3", "hall.4", "hall.5"]
        #expect(throws: PlacementError.noNextUpgrade) {
            try ConstructionEngine.startUpgrade(hall, in: s, data: data)
        }
    }

    // MARK: edit

    @Test("move and rotate are free; a quarter turn keeps the corner or refuses")
    func moveRotate() throws {
        var s = base()
        let (s1, mill) = try self.place("mill", 2, 0, in: { var x = s; x.buildings[0].upgradesOwned = ["hall.2"]; return x }())
        s = s1
        let wallet = s.wallet
        s = try ConstructionEngine.move(mill, to: GridPosition(column: 0, row: 1), in: s, data: data).state
        #expect(s.building(mill)?.anchor == GridPosition(column: 0, row: 1))
        let turned = try ConstructionEngine.rotate(mill, in: s, data: data)
        #expect(turned.state.building(mill)?.rotation == 1)
        #expect(turned.state.building(mill)?.anchor == GridPosition(column: 0, row: 1))
        #expect(turned.state.wallet == wallet)
        // Push it to the right edge so the turned 3-wide footprint no longer fits.
        let edge = try ConstructionEngine.move(mill, to: GridPosition(column: 4, row: 0), in: s, data: data).state
        #expect(throws: PlacementError.outOfBounds) { try ConstructionEngine.rotate(mill, in: edge, data: data) }
    }

    @Test("move onto another building is refused")
    func moveOverlap() throws {
        let (s, farm) = try place("farm", 0, 0, in: base())
        #expect(throws: PlacementError.overlap) {
            try ConstructionEngine.move(farm, to: GridPosition(column: -3, row: -3), in: s, data: data)
        }
    }

    @Test("the Hall can be moved and turned")
    func hallMoves() throws {
        let s = base()
        let r = try ConstructionEngine.move(s.buildings[0].id, to: GridPosition(column: -3, row: -2), in: s, data: data)
        #expect(r.state.buildings[0].anchor == GridPosition(column: -3, row: -2))
    }

    @Test("a scaffold can be moved and turned")
    func scaffoldMoves() throws {
        let (s, farm) = try place("farm", 0, 0, in: base())
        _ = try ConstructionEngine.move(farm, to: GridPosition(column: 1, row: 0), in: s, data: data)
        _ = try ConstructionEngine.rotate(farm, in: s, data: data)
    }
}

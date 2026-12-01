import Foundation
import Testing
@testable import SlimCityCore

@Suite("People and workers")
struct PeopleTests {
    private let data = T.data
    private func city(_ buildings: PlacedBuilding...) -> CityState {
        CityState(wallet: .zero, buildings: buildings)
    }

    @Test("before the Hall opens: 1 person, cap 1")
    func beforeHall() {
        let s = city(T.building("hall", status: .ready), T.building("house", status: .scaffold))
        let p = People.summary(s, data: data)
        #expect(p.total == 1)
        #expect(p.constructionCap == 1)
    }

    @Test("an open Hall adds a person and gives cap 2; a house adds 2; a house upgrade adds 1")
    func openHall() {
        var s = city(T.building("hall"))
        #expect(People.summary(s, data: data).total == 2)
        s.buildings.append(T.building("house", upgrades: ["house.1"]))
        #expect(People.summary(s, data: data).total == 5)
        #expect(People.summary(s, data: data).constructionCap == 2)
    }

    @Test("the Workshop adds a construction worker")
    func workshop() {
        let s = city(T.building("hall"), T.building("carpenter"))
        #expect(People.summary(s, data: data).constructionCap == 3)
    }

    @Test("a cap of 4 with 2 people gives 2 workers")
    func capVersusPeople() {
        // Hall 1 + base 1 = 2 people; Hall 2 + 2 workshops = cap 4.
        let s = city(T.building("hall"), T.building("carpenter"), T.building("carpenter"))
        let p = People.summary(s, data: data)
        #expect(p.total == 2)
        #expect(p.constructionCap == 4)
        #expect(p.effectiveConstructionWorkers == 2)
    }

    @Test("free = total - stationed - working")
    func free() {
        var s = city(T.building("hall"), T.building("house"), T.building("farm", stationed: 2))
        s.buildings.append(T.building("farm", status: .scaffold,
                                      scaffold: Scaffold(target: .newBuilding, cost: .zero, workers: 1)))
        let p = People.summary(s, data: data)
        #expect(p.total == 4)
        #expect(p.stationed == 2)
        #expect(p.working == 1)
        #expect(p.free == 1)
    }

    @Test("stationing stops at capacity and at the free pool")
    func stationLimits() throws {
        var s = city(T.building("hall"), T.building("house"), T.building("house"), T.building("farm"))
        let farm = s.buildings[3].id            // 6 people, capacity 3
        for _ in 0..<3 { s = try ConstructionEngine.addStationed(farm, in: s, data: data).state }
        #expect(throws: PlacementError.workerLimit) { try ConstructionEngine.addStationed(farm, in: s, data: data) }
        #expect(s.building(farm)?.stationed == 3)
        // a second farm: 3 free people left, then none
        s.buildings.append(T.building("farm"))
        let second = s.buildings[4].id
        for _ in 0..<3 { s = try ConstructionEngine.addStationed(second, in: s, data: data).state }
        #expect(People.summary(s, data: data).free == 0)
        s.buildings.append(T.building("farm"))
        #expect(throws: PlacementError.noWorkersFree) {
            try ConstructionEngine.addStationed(s.buildings[5].id, in: s, data: data)
        }
    }

    @Test("a worker needs a free person, a cap slot and room on the scaffold")
    func workerLimits() throws {
        let scaffold = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 1))
        var s = city(T.building("hall"), T.building("house"),
                     T.building("farm", status: .scaffold, scaffold: scaffold),
                     T.building("farm", status: .scaffold, scaffold: scaffold))
        let a = s.buildings[2].id, b = s.buildings[3].id   // 4 people, cap 2
        s = try ConstructionEngine.addWorker(a, in: s, data: data).state
        s = try ConstructionEngine.addWorker(a, in: s, data: data).state
        #expect(throws: PlacementError.noWorkersFree) { try ConstructionEngine.addWorker(b, in: s, data: data) }
        s = try ConstructionEngine.removeWorker(a, in: s).state
        s = try ConstructionEngine.addWorker(b, in: s, data: data).state
        #expect(People.summary(s, data: data).working == 2)
    }

    @Test("workers per scaffold stop at maxWorkersPerScaffold")
    func perScaffoldLimit() throws {
        let scaffold = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 1), workers: 3)
        let s = city(T.building("hall"), T.building("carpenter"), T.building("carpenter"),
                     T.building("house"), T.building("house"),
                     T.building("farm", status: .scaffold, scaffold: scaffold))
        #expect(throws: PlacementError.workerLimit) {
            try ConstructionEngine.addWorker(s.buildings[5].id, in: s, data: data)
        }
    }

    @Test("a ready scaffold takes no workers")
    func readyTakesNone() {
        let s = city(T.building("hall"), T.building("farm", status: .ready,
                                                    scaffold: Scaffold(target: .newBuilding, cost: .zero)))
        #expect(throws: PlacementError.wrongStatus) {
            try ConstructionEngine.addWorker(s.buildings[1].id, in: s, data: data)
        }
    }

    @Test("an open building keeps its people during an upgrade and can be restaffed")
    func upgradingStaffed() throws {
        let upgrading = Scaffold(target: .upgrade("farm.1"), cost: .zero)
        let s = city(T.building("hall"), T.building("house"),
                     T.building("farm", stationed: 1, scaffold: upgrading))
        #expect(People.summary(s, data: data).stationed == 1)
        _ = try ConstructionEngine.addStationed(s.buildings[2].id, in: s, data: data)
    }

    @Test("shrink drops workers when the cap falls (workshop lost)")
    func shrinkCap() throws {
        let scaffold = Scaffold(target: .newBuilding, cost: .zero, workers: 1)
        let s = city(T.building("hall"), T.building("house"),
                     T.building("farm", status: .scaffold, scaffold: scaffold),
                     T.building("farm", status: .scaffold, scaffold: scaffold),
                     T.building("farm", status: .scaffold, scaffold: scaffold))
        // 3 workers, cap 2 (no workshop): the later scaffold loses its worker.
        let changes = People.shrinkChanges(s, data: data)
        #expect(changes == [.workersChanged(id: s.buildings[4].id, count: 0)])
    }
}

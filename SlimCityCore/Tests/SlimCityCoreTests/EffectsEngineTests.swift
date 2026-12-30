import Foundation
import Testing
@testable import SlimCityCore

@Suite("EffectsEngine")
struct EffectsEngineTests {
    private func food(_ s: CityState) -> Decimal {
        EffectsEngine.total(.food, in: s, catalog: T.catalog, layout: .empty)
    }

    @Test("ticket 02 worked example: adds 20, multiplier 1.584, food 31.68")
    func workedExample() {
        let farmA = T.building("farm", stationed: 1)
        let farmB = T.building("farm", upgrades: ["farm.1"], stationed: 2)
        let s = T.state(farmA, farmB)
        #expect(EffectsEngine.adds(target: "food", in: s, catalog: T.catalog, layout: .empty) == 20)
        #expect(EffectsEngine.multiplier(target: "food", in: s, catalog: T.catalog, layout: .empty) == Decimal(string: "1.584")!)
        #expect(food(s) == Decimal(string: "31.68")!)
    }

    @Test("no buildings: adds 0, multiplier 1")
    func empty() {
        let s = CityState()
        #expect(EffectsEngine.adds(target: "food", in: s, catalog: T.catalog, layout: .empty) == 0)
        #expect(EffectsEngine.multiplier(target: "food", in: s, catalog: T.catalog, layout: .empty) == 1)
    }

    @Test("a scaffold and a ready building contribute nothing")
    func notOpen() {
        let s = T.state(
            T.building("farm", status: .scaffold, stationed: 1),
            T.building("farm", status: .ready, stationed: 1))
        #expect(food(s) == 0)
    }

    @Test("per person repeats once per person stationed")
    func perPerson() {
        #expect(food(T.state(T.building("farm", stationed: 0))) == 10)
        #expect(food(T.state(T.building("farm", stationed: 1))) == Decimal(string: "11")!)
        #expect(food(T.state(T.building("farm", stationed: 2))) == Decimal(string: "12.1")!)
    }

    @Test("people beyond the capacity do not count")
    func cappedByCapacity() {
        let capped = food(T.state(T.building("farm", stationed: 9)))
        #expect(capped == food(T.state(T.building("farm", stationed: 3))))
        #expect(capped == Decimal(string: "13.31")!)
    }

    @Test("an upgrade in progress keeps the old effects until it opens")
    func upgradeInProgress() {
        let scaffold = Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 24, gold: 20))
        let upgrading = T.state(T.building("farm", stationed: 1, scaffold: scaffold))
        #expect(food(upgrading) == 11)
        let opened = T.state(T.building("farm", upgrades: ["farm.1"], stationed: 1))
        #expect(food(opened) == 12)
    }

    @Test("people and construction workers sum from open buildings")
    func nonResourceTargets() {
        let s = T.state(T.building("hall"), T.building("house"), T.building("house", upgrades: ["house.1"]))
        #expect(EffectsEngine.total(target: "people", in: s, catalog: T.catalog, layout: .empty) == Decimal(6)) // hall 1 + house 2 + upgraded house 3
        #expect(EffectsEngine.total(target: "constructionWorkers", in: s, catalog: T.catalog, layout: .empty) == 2)
    }

    @Test("type scope reaches every open copy; the upgrade node counts once per copy")
    func typeScope() {
        let tower = BuildingDefinition(
            id: "tower", displayName: "Tower", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            workerCapacity: 1,
            effects: [Effect(kind: .add, target: "gold", amount: 1, scope: .type)],
            upgrades: [UpgradeNode(id: "tower.1", cost: .zero,
                                   effects: [Effect(kind: .add, target: "gold", amount: 10, scope: .type)])])
        let catalog = BuildingCatalog(definitions: [tower])
        let s = CityState(buildings: [T.building("tower"), T.building("tower", upgrades: ["tower.1"])])
        // Two open copies: each gets +1 (base) and +10 (node held by one copy).
        #expect(EffectsEngine.adds(target: "gold", in: s, catalog: catalog, layout: .empty) == 22)
    }

    @Test("neighbors scope is parsed and ignored")
    func neighborsIgnored() {
        let def = BuildingDefinition(
            id: "x", displayName: "X", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            effects: [Effect(kind: .add, target: "gold", amount: 5, scope: .neighbors)])
        let s = CityState(buildings: [T.building("x")])
        #expect(EffectsEngine.total(.gold, in: s, catalog: BuildingCatalog(definitions: [def]), layout: .empty) == 0)
    }
}

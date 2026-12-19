import Foundation
import Testing
@testable import SlimCityCore

@Suite("Placement and pricing")
struct PlacementTests {
    private let rich = ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000)
    private func def(_ id: String) -> BuildingDefinition { T.catalog.definition(for: id)! }
    private func city(_ wallet: ResourceBundle, _ buildings: PlacedBuilding...) -> CityState {
        CityState(wallet: wallet, buildings: buildings)
    }
    private func check(
        _ id: String, _ c: Int = 0, _ r: Int = 0, rotation: Int = 0, in s: CityState
    ) throws(PlacementError) {
        try Placement.check(def(id), anchor: GridPosition(column: c, row: r), rotation: rotation, in: s, data: T.data)
    }

    @Test("the first Hall can be placed on an empty city")
    func firstHall() throws {
        try check("hall", -1, -1, in: city(rich))
    }

    @Test("locked below the unlock level")
    func locked() {
        let s = city(rich, T.building("hall", at: GridPosition(column: -4, row: -4)))
        #expect(throws: PlacementError.locked(level: 2)) { try check("mill", 0, 0, in: s) }
        #expect(throws: PlacementError.locked(level: 1)) { try check("farm", 0, 0, in: city(rich)) }
    }

    @Test("a higher Hall level unlocks a building")
    func unlocked() throws {
        let s = city(rich, T.building("hall", at: GridPosition(column: -4, row: -4), upgrades: ["hall.2"]))
        try check("mill", 0, 0, in: s)
    }

    @Test("timed: an empty wallet does not stop placing")
    func timedNoWallet() {
        let hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        #expect(throws: Never.self) { try check("house", 0, 0, in: city(.zero, hall)) }
    }

    @Test("instant: not enough resources, compared exactly")
    func resources() {
        let hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        func instant(_ s: CityState) throws(PlacementError) {
            try Placement.check(def("house"), anchor: GridPosition(column: 0, row: 0), rotation: 0, in: s, data: T.data, mode: .instant)
        }
        let short = city(ResourceBundle(wood: Decimal(string: "14.999")!, gold: 50), hall)
        #expect(throws: PlacementError.notEnoughResources) { try instant(short) }
        let exact = city(ResourceBundle(wood: 15, gold: 50), hall)
        #expect(throws: Never.self) { try instant(exact) }
    }

    @Test("the fourth open scaffold is refused; a ready one does not count")
    func scaffoldCap() {
        func scaffold(_ c: Int, status: BuildingStatus = .scaffold) -> PlacedBuilding {
            T.building("house", at: GridPosition(column: c, row: 2), status: status,
                       scaffold: Scaffold(target: .newBuilding, cost: .zero))
        }
        let hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        let three = city(.zero, hall, scaffold(0), scaffold(2), scaffold(4))
        #expect(Placement.openScaffolds(in: three) == 3)
        #expect(throws: PlacementError.tooManyScaffolds) { try check("house", 0, 0, in: three) }
        let oneReady = city(.zero, hall, scaffold(0, status: .ready), scaffold(2), scaffold(4))
        #expect(throws: Never.self) { try check("house", 0, 0, in: oneReady) }
    }

    @Test("an upgrade in progress and the Hall upgrade take a slot")
    func upgradesCount() {
        var hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        hall.scaffold = Scaffold(target: .upgrade("hall.2"), cost: .zero)
        var farm = T.building("farm", at: GridPosition(column: 4, row: 4))
        farm.scaffold = Scaffold(target: .upgrade("farm.1"), cost: .zero)
        let house = T.building("house", at: GridPosition(column: 0, row: 2), status: .scaffold,
                               scaffold: Scaffold(target: .newBuilding, cost: .zero))
        let s = city(.zero, hall, farm, house)
        #expect(Placement.openScaffolds(in: s) == 3)
        #expect(throws: PlacementError.tooManyScaffolds) { try check("house", 0, 0, in: s) }
    }

    @Test("maxOpenScaffolds is read from data")
    func capFromData() throws {
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: #require(Bundle.module.url(forResource: "game-data", withExtension: "json")))) as! [String: Any]
        var c = json["construction"] as! [String: Any]
        c["maxOpenScaffolds"] = 1
        json["construction"] = c
        let data = try GameData.decode(JSONSerialization.data(withJSONObject: json))
        let hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        let one = T.building("house", at: GridPosition(column: 0, row: 2), status: .scaffold,
                             scaffold: Scaffold(target: .newBuilding, cost: .zero))
        #expect(throws: PlacementError.tooManyScaffolds) {
            try Placement.check(data.catalog.definition(for: "house")!, anchor: GridPosition(column: 0, row: 0),
                                rotation: 0, in: city(.zero, hall, one), data: data)
        }
    }

    @Test("out of bounds")
    func bounds() {
        let s = city(rich, T.building("hall", at: GridPosition(column: -4, row: -4)))
        #expect(throws: PlacementError.outOfBounds) { try check("house", 3, 0, in: s) }
        #expect(throws: PlacementError.outOfBounds) { try check("house", -5, 0, in: s) }
    }

    @Test("overlap, and a rotated footprint overlaps by its turned cells")
    func overlap() throws {
        let s = city(rich,
                     T.building("hall", at: GridPosition(column: -4, row: -4)),
                     T.building("house", at: GridPosition(column: 0, row: 0)))
        #expect(throws: PlacementError.overlap) { try check("house", 1, 1, in: s) }
        try check("house", 2, 0, in: s)
        // A mill is 2 wide and 3 tall; turned it is 3 wide and 2 tall.
        let mill = city(rich,
                        T.building("hall", at: GridPosition(column: -4, row: -4), upgrades: ["hall.2"]),
                        T.building("house", at: GridPosition(column: 2, row: 0)))
        try check("mill", 0, 0, rotation: 0, in: mill)
        #expect(throws: PlacementError.overlap) { try check("mill", 0, 0, rotation: 1, in: mill) }
    }

    @Test("only one Village Hall")
    func hallLimit() {
        let s = city(rich, T.building("hall", at: GridPosition(column: -4, row: -4)))
        #expect(throws: PlacementError.hallLimit) { try check("hall", 0, 0, in: s) }
    }

    @Test("a move ignores the building itself and its cost")
    func moveIgnoresSelf() throws {
        let house = T.building("house", at: GridPosition(column: 0, row: 0))
        let s = city(.zero, T.building("hall", at: GridPosition(column: -4, row: -4)), house)
        try Placement.check(def("house"), anchor: GridPosition(column: 1, row: 0), rotation: 0,
                            in: s, data: T.data, ignoring: house.id)
    }

    @Test("a Hall can be moved even though one exists")
    func moveHall() throws {
        let hall = T.building("hall", at: GridPosition(column: -4, row: -4))
        try Placement.check(def("hall"), anchor: GridPosition(column: 0, row: 0), rotation: 0,
                            in: city(.zero, hall), data: T.data, ignoring: hall.id)
    }

    // MARK: cost growth

    @Test("cost is base x 1.2^copies, from the shared default")
    func costGrowth() {
        let farm = def("farm")
        var s = city(rich)
        #expect(Pricing.cost(of: farm, in: s, data: T.data) == ResourceBundle(wood: 24, gold: 30))
        s.buildings = [T.building("farm"), T.building("farm")]
        let second = Pricing.cost(of: farm, in: s, data: T.data)
        #expect(second[.wood] == Decimal(string: "34.56")!)  // 24 x 1.44
        #expect(second[.gold] == Decimal(string: "43.2")!)   // 30 x 1.44
    }

    @Test("deleting a copy lowers the next price")
    func deleteLowers() {
        var s = city(rich, T.building("farm"), T.building("farm"))
        let before = Pricing.cost(of: def("farm"), in: s, data: T.data)
        s.buildings.removeLast()
        let after = Pricing.cost(of: def("farm"), in: s, data: T.data)
        #expect(after[.wood] < before[.wood])
        #expect(after[.wood] == Decimal(string: "28.8")!)
    }

    @Test("a per-building growth overrides the shared default")
    func override() {
        let custom = BuildingDefinition(
            id: "c", displayName: "C", footprint: Footprint(w: 1, h: 1),
            baseCost: ResourceBundle(wood: 10), costGrowth: 2)
        let s = CityState(buildings: [T.building("c"), T.building("c"), T.building("c")])
        #expect(Pricing.cost(of: custom, in: s, data: T.data)[.wood] == 80)
    }

    // MARK: upgrades

    private func hallWithRequirements(wallet: ResourceBundle) -> CityState {
        CityState(wallet: wallet, buildings: [
            T.building("hall", at: GridPosition(column: -4, row: -4)),
            T.building("house", at: GridPosition(column: 0, row: 0)),
            T.building("farm", at: GridPosition(column: 2, row: 0)),
        ])
    }

    @Test("a Hall upgrade needs one of each required building, open")
    func hallNeedsBuildings() throws {
        let hallID = { (s: CityState) in s.buildings[0].id }
        var s = hallWithRequirements(wallet: rich)
        let node = try Placement.checkUpgrade(buildingID: hallID(s), in: s, data: T.data)
        #expect(node.id == "hall.2")
        s.buildings[2].status = .scaffold
        #expect(throws: PlacementError.needsBuildings(["farm"])) {
            try Placement.checkUpgrade(buildingID: hallID(s), in: s, data: T.data)
        }
    }

    @Test("instant: an upgrade needs the exact cost")
    func upgradeCost() {
        let s = hallWithRequirements(wallet: ResourceBundle(food: 300, wood: 90, stone: 36, gold: 299))
        #expect(throws: PlacementError.notEnoughResources) {
            try Placement.checkUpgrade(buildingID: s.buildings[0].id, in: s, data: T.data, mode: .instant)
        }
        #expect(throws: Never.self) {
            try Placement.checkUpgrade(buildingID: s.buildings[0].id, in: s, data: T.data)
        }
    }

    @Test("one upgrade at a time")
    func oneAtATime() {
        var s = hallWithRequirements(wallet: rich)
        s.buildings[0].scaffold = Scaffold(target: .upgrade("hall.2"), cost: .zero)
        #expect(throws: PlacementError.upgradeInProgress) {
            try Placement.checkUpgrade(buildingID: s.buildings[0].id, in: s, data: T.data)
        }
    }

    @Test("the top Hall level offers no upgrade")
    func topLevel() {
        var s = hallWithRequirements(wallet: rich)
        s.buildings[0].upgradesOwned = ["hall.2", "hall.3", "hall.4", "hall.5"]
        #expect(throws: PlacementError.noNextUpgrade) {
            try Placement.checkUpgrade(buildingID: s.buildings[0].id, in: s, data: T.data)
        }
    }

    @Test("a building that is not open cannot upgrade; an unknown id is not found")
    func upgradeStatus() {
        var s = hallWithRequirements(wallet: rich)
        s.buildings[2].status = .ready
        #expect(throws: PlacementError.wrongStatus) {
            try Placement.checkUpgrade(buildingID: s.buildings[2].id, in: s, data: T.data)
        }
        #expect(throws: PlacementError.notFound) {
            try Placement.checkUpgrade(buildingID: UUID(), in: s, data: T.data)
        }
    }

    @Test("needs and blocks rules")
    func needsBlocks() {
        let def = BuildingDefinition(
            id: "x", displayName: "X", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            upgrades: [
                UpgradeNode(id: "x.1", cost: .zero, blocks: ["x.2"]),
                UpgradeNode(id: "x.2", cost: .zero),
                UpgradeNode(id: "x.3", cost: .zero, needs: ["x.2"]),
            ])
        var data = T.data
        data = GameData(replacingBuildings: data.buildings + [def], of: data)
        let b = T.building("x", upgrades: ["x.1"])
        let s = CityState(buildings: [b])
        #expect(throws: PlacementError.upgradeUnavailable) {
            try Placement.checkUpgrade(buildingID: b.id, nodeID: "x.2", in: s, data: data)
        }
        #expect(throws: PlacementError.upgradeUnavailable) {
            try Placement.checkUpgrade(buildingID: b.id, nodeID: "x.3", in: s, data: data)
        }
        #expect(throws: PlacementError.unknownUpgrade) {
            try Placement.checkUpgrade(buildingID: b.id, nodeID: "x.9", in: s, data: data)
        }
    }
}

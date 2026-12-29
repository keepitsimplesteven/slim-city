import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

// Terrain and roads in the UI models (R4.5, R8). Headless: they check the text and
// the values the views read, not how anything looks. They use the real terrain layout.

private let real: GameData = { try! GameData.load() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

@MainActor
private func vmWithHall(level: Int = 1) throws -> CityViewModel {
    let vm = CityViewModel(
        data: real, store: nil, router: Router(), clock: FixedClock(t0),
        defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
    vm.beginPlacement(GameData.hallID)
    vm.confirmPlacement()
    for type in ResourceType.allCases { vm.debugAdd(type, amount: 500) }
    vm.turnTipsOff()
    vm.setTips(true)
    vm.router.dismiss()
    if level >= 2 {
        var s = vm.state
        s.buildings[0].upgradesOwned = (2...level).map { "hall.\($0)" }
        vm.handle(.synced(report(vm, state: s)))
    }
    return vm
}

/// Replaces the city with the Hall and some open buildings.
@MainActor
private func setCity(_ vm: CityViewModel, _ extra: [PlacedBuilding]) {
    var s = vm.state
    s.buildings = [s.buildings[0]] + extra
    vm.handle(.synced(report(vm, state: s)))
}

@MainActor
private func report(_ vm: CityViewModel, state: CityState) -> SyncReport {
    let p = vm.paid
    let result = SyncResult(events: [], paid: p, payout: .zero, capReached: [], at: t0)
    return SyncReport(
        state: state, paid: p, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(), result: result,
        readyIDs: [], log: vm.log, at: t0,
        collected: CollectedPayload(gained: .zero, foodEaten: 0, capReached: [], sinceLast: 600),
        newestSampleAt: nil)
}

private func open(_ id: String, _ column: Int, _ row: Int) -> PlacedBuilding {
    PlacedBuilding(definitionID: id, anchor: GridPosition(column: column, row: row), status: .open)
}

@MainActor
@Suite("Terrain and connection in the UI models (R8)")
struct TerrainPopoverTests {
    // The Hall covers cells -1 to 1. Farm 1 touches it, farm 2 touches farm 1, farm 3 stands on fields far away.
    private func threeFarms() throws -> (CityViewModel, [PlacedBuilding]) {
        let vm = try vmWithHall()
        let farms = [open("farm", 2, -1), open("farm", 2, 2), open("farm", -5, 2)]
        setCity(vm, farms)
        return (vm, farms)
    }

    @Test("the plural of a building name")
    func plural() {
        #expect(ResourcePopoverModel.plural("Farm") == "Farms")
        #expect(ResourcePopoverModel.plural("Quarry") == "Quarries")
        #expect(ResourcePopoverModel.plural("Lumber mill") == "Lumber mills")
        #expect(ResourcePopoverModel.plural("Bank") == "Banks")
    }

    @Test("with no producer, the popover has no connected line")
    func noProducers() throws {
        let vm = try vmWithHall()
        let text = vm.resourcePopover(.food).text
        #expect(!text.contains("connected"))
        #expect(!text.contains("Not connected"))
        #expect(text.contains("100 base + 0 building bonus\nx 1 worker bonus"))
    }

    @Test("two of three Farms connected: the connected line, the hint, and the terrain part")
    func twoOfThree() throws {
        let (vm, _) = try threeFarms()
        let lines = vm.resourcePopover(.food).text.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex { $0.hasPrefix("Closing your move ring gives") })
        #expect(lines[start] == "Closing your move ring gives 265.5 Food.")
        #expect(lines[start + 1] == "100 base + 18 building bonus (18 from terrain)")
        #expect(lines[start + 2] == "x 1 worker bonus")
        #expect(lines[start + 3] == "x 2.25 connected bonus (2 of 3 Farms connected)")
        #expect(lines[start + 4] == "Not connected: Farm (x1.5 Food)")
    }

    @Test("all Farms connected: no hint line")
    func allConnected() throws {
        let vm = try vmWithHall()
        setCity(vm, [open("farm", 2, -1), open("farm", 2, 2)])
        let text = vm.resourcePopover(.food).text
        #expect(text.contains("x 2.25 connected bonus (2 of 2 Farms connected)"))
        #expect(!text.contains("Not connected"))
        #expect(!text.contains("from terrain"))
    }

    @Test("the connected line sits between the worker line and the other line")
    func order() throws {
        let (vm, _) = try threeFarms()
        let text = vm.resourcePopover(.food).text
        let worker = try #require(text.range(of: "worker bonus"))
        let connected = try #require(text.range(of: "connected bonus"))
        #expect(worker.lowerBound < connected.lowerBound)
    }

    @Test("the building card: connected state and the terrain count")
    func sheetModel() throws {
        let (vm, farms) = try threeFarms()
        let near = try #require(vm.state.buildings.first { $0.anchor == farms[0].anchor })
        let far = try #require(vm.state.buildings.first { $0.anchor == farms[2].anchor })
        #expect(vm.sheetModel(for: near).isConnected == true)
        #expect(vm.sheetModel(for: near).terrainLine == "0 of 9 tiles on fields")
        #expect(vm.sheetModel(for: far).isConnected == false)
        #expect(vm.sheetModel(for: far).terrainLine == "9 of 9 tiles on fields")
        let hall = vm.state.buildings[0]
        #expect(vm.sheetModel(for: hall).isConnected == nil)
        #expect(vm.sheetModel(for: hall).terrainLine == nil)
    }

    @Test("the connected badge shows on a connected Farm only")
    func badge() throws {
        let (vm, farms) = try threeFarms()
        let near = try #require(vm.state.buildings.first { $0.anchor == farms[0].anchor })
        let far = try #require(vm.state.buildings.first { $0.anchor == farms[2].anchor })
        #expect(vm.badges[near.id]?.map(\.id) == ["connected"])
        #expect(vm.badges[far.id] == nil)
    }
}

@MainActor
@Suite("Placement preview on terrain, and roads (R4.5, R8.6)")
struct TerrainPreviewTests {
    @Test("a House on woods is blocked, and its cells are marked")
    func houseOnWoods() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: -5, row: -5))
        let p = try #require(vm.preview)
        #expect(p.error == .terrain)
        #expect(p.illegalTerrainCells.count == 4)
        #expect(p.matchingTiles == nil)
        vm.confirmPlacement()                  // blocked: nothing happens
        #expect(vm.state.buildings.count == 1)
    }

    @Test("a Lumber mill on woods is valid and shows its matching tile count")
    func millOnWoods() throws {
        let vm = try vmWithHall(level: 2)
        vm.beginPlacement("mill")
        vm.tapCell(GridPosition(column: -5, row: -5))
        let p = try #require(vm.preview)
        #expect(p.error == nil)
        #expect(p.illegalTerrainCells.isEmpty)
        #expect(p.matchingTiles == 6)
        vm.tapCell(GridPosition(column: 3, row: 3))
        #expect(vm.preview?.matchingTiles == 0)
        #expect(vm.preview?.isValid == true)
    }

    @Test("a Farm on fields counts nine tiles; on plains, none")
    func farmCounts() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -5, row: 2))
        #expect(vm.preview?.matchingTiles == 9)
        vm.tapCell(GridPosition(column: 2, row: 2))
        #expect(vm.preview?.matchingTiles == 0)
    }

    @Test("after a road is placed, placement stays on so a line can be laid")
    func roadStaysOn() throws {
        let vm = try vmWithHall(level: 2)
        let wood = vm.state.wallet[.wood]
        vm.beginPlacement("road")
        vm.tapCell(GridPosition(column: 3, row: 3))
        vm.confirmPlacement()
        #expect(vm.state.buildings.count == 2)
        let p = try #require(vm.preview)
        #expect(p.definitionID == "road")
        #expect(p.error == .overlap)           // blocked by the road just placed, until the next tap
        vm.tapCell(GridPosition(column: 4, row: 3))
        #expect(vm.preview?.isValid == true)
        vm.confirmPlacement()
        #expect(vm.state.buildings.count == 3)
        #expect(vm.state.buildings.allSatisfy { $0.status == .open })
        #expect(vm.state.wallet[.wood] < wood)
        vm.cancelPlacement()
        #expect(vm.preview == nil)
    }

    @Test("a House ends placement after it is placed")
    func houseEnds() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: 2))
        vm.confirmPlacement()
        #expect(vm.state.buildings.count == 2)
        #expect(vm.preview == nil)
    }

    @Test("a road without enough wood is blocked on the preview")
    func roadNeedsWood() throws {
        let vm = try vmWithHall(level: 2)
        var poor = vm.state
        poor.wallet = .zero
        vm.handle(.synced(report(vm, state: poor)))
        vm.beginPlacement("road")
        vm.tapCell(GridPosition(column: 3, row: 3))
        #expect(vm.preview?.error == .notEnoughResources)
    }
}

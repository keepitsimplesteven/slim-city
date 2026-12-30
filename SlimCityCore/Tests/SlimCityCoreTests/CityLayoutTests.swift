import Foundation
import Testing
@testable import SlimCityCore

/// R3, R5, R6, R7: terrain adds, connection, connected effects and the earning formula.
/// Uses the real data with a small map of its own, so each case controls its terrain.
@Suite("City layout, terrain adds and connection (R3, R5, R6, R7)")
struct CityLayoutTests {
    private let legend = T.realData.terrain.legend
    private let day = DayKey(year: 1970, month: 1, day: 12)
    private let t0 = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    /// The real data with an 18x18 plains map and `set` cells (column, row) changed.
    private func world(_ set: [(Int, Int, Character)] = []) -> GameData {
        var grid = Array(repeating: Array(repeating: Character("P"), count: 18), count: 18)
        for (column, row, ch) in set { grid[row + 9][column + 9] = ch }
        let rules = TerrainRules(legend: legend, rows: grid.map { String($0) })
        return GameData(replacingTerrain: rules, of: T.realData)
    }

    private func hall(status: BuildingStatus = .open) -> PlacedBuilding {
        T.building("hall", at: GridPosition(column: 0, row: 0), status: status)
    }

    private func layout(_ buildings: [PlacedBuilding], _ data: GameData) -> CityLayout {
        CityLayout.make(CityState(buildings: buildings), data: data)
    }

    // MARK: connection (R5)

    @Test("a building that touches the Hall is connected, and the Hall is connected")
    func touching() {
        let h = hall(), farm = T.building("farm", at: GridPosition(column: 3, row: 0))
        let l = layout([h, farm], world())
        #expect(l.connected == [h.id, farm.id])
    }

    @Test("a one-tile gap breaks it, and a road in the gap joins it")
    func gapAndRoad() {
        let h = hall(), farm = T.building("farm", at: GridPosition(column: 4, row: 0))
        #expect(layout([h, farm], world()).connected == [h.id])
        let road = T.building("road", at: GridPosition(column: 3, row: 1))
        #expect(layout([h, farm, road], world()).connected == [h.id, farm.id, road.id])
    }

    @Test("a diagonal touch does not connect")
    func diagonal() {
        let h = hall(), farm = T.building("farm", at: GridPosition(column: 3, row: 3))
        #expect(layout([h, farm], world()).connected == [h.id])
    }

    @Test("a scaffold in the chain breaks it, and finishing it joins the chain")
    func scaffoldInChain() {
        let h = hall()
        var house = T.building("house", at: GridPosition(column: 3, row: 0), status: .scaffold)
        let farm = T.building("farm", at: GridPosition(column: 5, row: 0))
        #expect(layout([h, house, farm], world()).connected == [h.id])
        house.status = .open
        #expect(layout([h, house, farm], world()).connected == [h.id, house.id, farm.id])
    }

    @Test("a scaffold is never connected itself")
    func scaffoldNotConnected() {
        let h = hall(), farm = T.building("farm", at: GridPosition(column: 3, row: 0), status: .scaffold)
        #expect(layout([h, farm], world()).connected == [h.id])
    }

    @Test("no Hall, or a Hall that is still a scaffold, means nothing is connected")
    func noRoot() {
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0))
        #expect(layout([farm], world()).connected.isEmpty)
        #expect(layout([hall(status: .scaffold), farm], world()).connected.isEmpty)
    }

    @Test("deleting the bridging road disconnects what it joined")
    func deleteRoad() {
        let h = hall(), farm = T.building("farm", at: GridPosition(column: 4, row: 0))
        let road = T.building("road", at: GridPosition(column: 3, row: 1))
        #expect(layout([h, farm, road], world()).connected.contains(farm.id))
        #expect(!layout([h, farm], world()).connected.contains(farm.id))
    }

    // MARK: terrain tiles (R3)

    @Test("matching tiles are counted from the footprint, and a rotation changes which cells count")
    func matchingTiles() {
        // Woods on two cells of a 2x3 mill at (3,0): columns 3..4, rows 0..2.
        let data = world([(3, 0, "W"), (4, 0, "W"), (3, 1, "W")])
        let mill = T.building("mill", at: GridPosition(column: 3, row: 0))
        #expect(layout([hall(), mill], data).matchingTiles[mill.id] == 3)
        var turned = mill
        turned.rotation = 1                    // 3 wide, 2 tall: columns 3..5, rows 0..1
        #expect(layout([hall(), turned], data).matchingTiles[turned.id] == 3)
        let noBonus = T.building("house", at: GridPosition(column: 7, row: 7))
        #expect(layout([hall(), noBonus], data).matchingTiles[noBonus.id] == nil)
    }

    @Test("a producer on its terrain adds perTile per tile, and on plains adds 0")
    func terrainAdd() {
        let fields = (0..<3).flatMap { r in (3..<6).map { c in (c, r, Character("F")) } }
        let data = world(fields)
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0))
        let onFields = CityState(buildings: [hall(), farm])
        let l = CityLayout.make(onFields, data: data)
        #expect(EffectsEngine.adds(target: "food", in: onFields, catalog: data.catalog, layout: l) == 18)
        let plainFarm = T.building("farm", at: GridPosition(column: 7, row: 7))
        let onPlains = CityState(buildings: [hall(), plainFarm])
        let lp = CityLayout.make(onPlains, data: data)
        #expect(EffectsEngine.adds(target: "food", in: onPlains, catalog: data.catalog, layout: lp) == 0)
    }

    @Test("four of nine tiles give +8, and the quarry gives 0.5 per mountain tile")
    func partialAndQuarry() {
        let data = world([(3, 0, "F"), (4, 0, "F"), (3, 1, "F"), (4, 1, "F"), (5, 0, "M"), (6, 0, "M"), (5, 1, "M")])
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0))
        let quarry = T.building("quarry", at: GridPosition(column: 5, row: 0))
        let s = CityState(buildings: [hall(), farm, quarry])
        let l = CityLayout.make(s, data: data)
        #expect(EffectsEngine.adds(target: "food", in: s, catalog: data.catalog, layout: l) == 8)
        #expect(EffectsEngine.adds(target: "stone", in: s, catalog: data.catalog, layout: l) == Decimal(string: "1.5")!)
    }

    @Test("a scaffold or finished-but-closed building adds nothing")
    func scaffoldAddsNothing() {
        let fields = (0..<3).flatMap { r in (3..<6).map { c in (c, r, Character("F")) } }
        let data = world(fields)
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0), status: .scaffold)
        let s = CityState(buildings: [hall(), farm])
        let l = CityLayout.make(s, data: data)
        #expect(EffectsEngine.adds(target: "food", in: s, catalog: data.catalog, layout: l) == 0)
    }

    // MARK: connected effects and the formula (R6, R7)

    /// The owner's example: (30 base + 3 + 4) x 1.1^workers x 1.5 x 1.5, for wood and two connected mills.
    @Test("the owner's formula: two connected mills compound")
    func ownersFormula() {
        let woods: [(Int, Int, Character)] = [(3, 0, "W"), (4, 0, "W"), (3, 1, "W"), (3, 3, "W"), (4, 3, "W"), (3, 4, "W"), (4, 4, "W")]
        let data = world(woods)
        let mill1 = T.building("mill", at: GridPosition(column: 3, row: 0), stationed: 1)
        let mill2 = T.building("mill", at: GridPosition(column: 3, row: 3), stationed: 1)
        let s = CityState(buildings: [hall(), mill1, mill2])
        let b = EarningEngine.breakdown(.wood, in: s, data: data)
        #expect(b.base == 30)
        #expect(b.buildingBonus == 7)
        #expect(b.terrainBonus == 7)
        #expect(b.workerMultiplier == Decimal(string: "1.21")!)
        #expect(b.connectedMultiplier == Decimal(string: "2.25")!)
        #expect(b.otherMultiplier == 1)
        #expect(b.total == (30 + 3 + 4) * Decimal(string: "1.21")! * Decimal(string: "2.25")!)
        #expect(b.total == EarningEngine.dailyTotal(.wood, in: s, data: data))
        #expect(b.connection.producerCount == 2 && b.connection.connectedCount == 2 && b.connection.firstUnconnected == nil)
    }

    @Test("an unconnected producer gets x1.0, and the summary names the first one that is not connected")
    func unconnected() {
        let data = world()
        let near = T.building("farm", at: GridPosition(column: 3, row: 0))
        let far = T.building("farm", at: GridPosition(column: 6, row: 6))
        let s = CityState(buildings: [hall(), far, near])
        let b = EarningEngine.breakdown(.food, in: s, data: data)
        #expect(b.connectedMultiplier == Decimal(string: "1.5")!)
        #expect(b.connection.producerCount == 2 && b.connection.connectedCount == 1)
        #expect(b.connection.firstUnconnected == .init(definitionID: "farm", displayName: "Farm", multiplier: Decimal(string: "1.5")!))
        let alone = CityState(buildings: [hall(), far])
        let c = EarningEngine.breakdown(.food, in: alone, data: data)
        #expect(c.connectedMultiplier == 1)
        #expect(c.connection.connectedCount == 0)
    }

    @Test("a connected Bank multiplies gold, and the summary is empty for a resource with no connected producer")
    func bank() {
        let data = world()
        let bank = T.building("bank", at: GridPosition(column: 3, row: 0))
        let s = CityState(buildings: [hall(), bank])
        let gold = EarningEngine.breakdown(.gold, in: s, data: data)
        #expect(gold.connectedMultiplier == Decimal(string: "1.5")!)
        #expect(gold.buildingBonus == 10)
        let food = EarningEngine.breakdown(.food, in: s, data: data)
        #expect(food.connection == .none)
    }

    @Test("a scaffold building has no connected effect")
    func scaffoldNoConnectedEffect() {
        let data = world()
        let farm = T.building("farm", at: GridPosition(column: 3, row: 0), status: .scaffold)
        let b = EarningEngine.breakdown(.food, in: CityState(buildings: [hall(), farm]), data: data)
        #expect(b.connectedMultiplier == 1 && b.connection.producerCount == 0)
    }

    // MARK: the timed log (R7.3)

    @Test("a mill moved onto woods after a workout began does not change that workout's pay")
    func movedAfterWorkout() {
        let data = world([(6, 6, "W"), (7, 6, "W"), (6, 7, "W"), (7, 7, "W"), (6, 8, "W"), (7, 8, "W")])
        let mill = T.building("mill", at: GridPosition(column: 3, row: 0))
        var log = StateLog(baseline: CityState(buildings: [hall(), mill]))
        log.append(.moved(id: mill.id, anchor: GridPosition(column: 6, row: 6)), at: at(50))
        let samples = [SourceSample(start: at(0), end: at(100), value: 100)]
        let reading = SourceReading(source: .exercise, day: day, total: 100, goal: 100, samples: samples)
        let input = SyncInput(readings: [reading], now: at(10_000), lastSyncAt: at(0), calendar: utc)
        let r = EarningEngine.apply(input, paid: PaidProgress(), log: log, data: data)
        // Priced before the move: the mill stood off woods (0 tiles), connected to the Hall, so 30 x 1.5.
        #expect(r.payout[.wood] == 45)
        // The same workout started after the move is priced with the mill on 6 woods tiles, unconnected.
        let later = [SourceSample(start: at(60), end: at(100), value: 100)]
        let reading2 = SourceReading(source: .exercise, day: day, total: 100, goal: 100, samples: later)
        let input2 = SyncInput(readings: [reading2], now: at(10_000), lastSyncAt: at(0), calendar: utc)
        let r2 = EarningEngine.apply(input2, paid: PaidProgress(), log: log, data: data)
        #expect(r2.payout[.wood] == 36)        // (30 + 6) x 1.0
    }

    @Test("a road placed after a workout began does not connect that workout")
    func roadAfterWorkout() {
        let data = world()
        let farm = T.building("farm", at: GridPosition(column: 4, row: 0))
        let road = T.building("road", at: GridPosition(column: 3, row: 1))
        var log = StateLog(baseline: CityState(buildings: [hall(), farm]))
        log.append(.placed(road), at: at(50))
        let before = [SourceSample(start: at(0), end: at(40), value: 100)]
        let after = [SourceSample(start: at(60), end: at(100), value: 100)]
        func pay(_ samples: [SourceSample]) -> Decimal? {
            let reading = SourceReading(source: .move, day: day, total: 100, goal: 100, samples: samples)
            let input = SyncInput(readings: [reading], now: at(10_000), lastSyncAt: at(0), calendar: utc)
            return EarningEngine.apply(input, paid: PaidProgress(), log: log, data: data).payout[.food]
        }
        #expect(pay(before) == 100)             // farm not connected: x1.0 on base 100, no terrain add on plains
        #expect(pay(after) == 150)              // connected: x1.5
    }

    // MARK: the connected badge slot (R8.5)

    @Test("the connected badge shows only on connected buildings that gain from connection")
    func connectedBadge() {
        let data = world()
        let h = hall()
        let near = T.building("farm", at: GridPosition(column: 3, row: 0))
        let far = T.building("farm", at: GridPosition(column: 6, row: 6))
        let house = T.building("house", at: GridPosition(column: 0, row: 3))      // touches the Hall, gains nothing
        let state = CityState(buildings: [h, near, far, house])
        let badges = BadgeEvaluator.all(in: state, hungry: false, data: data)
        #expect(badges[near.id]?.map(\.id) == ["connected"])
        #expect(badges[far.id] == nil)
        #expect(badges[house.id] == nil)
        #expect(badges[h.id] == nil)
    }

    @Test("without a layout the connected badge never shows")
    func connectedBadgeNeedsLayout() {
        let near = T.building("farm", at: GridPosition(column: 3, row: 0))
        #expect(BadgeEvaluator.badges(for: near, hungry: false, data: world()).isEmpty)
    }
}

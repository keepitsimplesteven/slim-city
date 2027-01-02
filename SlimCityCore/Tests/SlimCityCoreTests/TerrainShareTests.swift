import Foundation
import Testing
@testable import SlimCityCore

/// R5.2: a building may need a share of its footprint on one terrain (the Dock's pier).
@Suite("Terrain share (R5.2)")
struct TerrainShareTests {
    /// A 2x3 pier test building: water or plains, at least half on water.
    private static let pier = BuildingDefinition(
        id: "testpier", displayName: "Test pier", footprint: Footprint(w: 2, h: 3),
        baseCost: ResourceBundle(gold: 1), unlockLevel: 1, allowedTerrain: [.water, .plains],
        terrainRequired: TerrainShare(terrain: .water, atLeast: Decimal(string: "0.5")!))

    private let data = GameData(
        replacingBuildings: T.realData.buildings + [pier], of: T.realData)

    /// A level 5 city (18x18, the whole map), so every water tile is in range.
    private var city: CityState {
        var hall = T.building("hall", at: GridPosition(column: -8, row: -8))
        hall.upgradesOwned = ["hall.2", "hall.3", "hall.4", "hall.5"]
        return CityState(wallet: ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000), buildings: [hall])
    }

    private func check(_ id: String, at anchor: GridPosition, rotation: Int = 0) throws {
        let def = try #require(data.catalog.definition(for: id))
        try Placement.check(def, anchor: anchor, rotation: rotation, in: city, data: data)
    }

    private struct NoSpot: Error {}

    /// The first anchor whose footprint has `water` water tiles and the rest plains (or any land with `anyLand`).
    private func anchor(water: Int, rotation: Int = 0, anyLand: Bool = false) throws -> GridPosition {
        let bounds = Grid.bounds(data.grid, hallLevel: 5)
        for row in bounds.minRow...bounds.maxRow {
            for column in bounds.minColumn...bounds.maxColumn {
                let a = GridPosition(column: column, row: row)
                let cells = Grid.cells(Self.pier.footprint, anchor: a, rotation: rotation)
                guard Grid.isInside(cells, bounds), !Grid.overlap(cells, hallCells) else { continue }
                let tiles = data.terrainMap.tiles(under: cells)
                let rest = tiles.filter { $0 != .water }
                if tiles.filter({ $0 == .water }).count == water, anyLand || rest.allSatisfy({ $0 == .plains }) { return a }
            }
        }
        throw NoSpot()
    }

    private var hallCells: [GridPosition] {
        Grid.cells(Footprint(w: 3, h: 3), anchor: GridPosition(column: -8, row: -8), rotation: 0)
    }

    @Test("a pier with all six cells on water passes")
    func allWater() throws { try check("testpier", at: anchor(water: 6)) }

    @Test("a pier with 3 of 6 on water and the rest plains passes")
    func threeOfSix() throws { try check("testpier", at: anchor(water: 3)) }

    /// A plains map with water at the given (array row, array column) tiles and optional woods.
    private func map(water: [(Int, Int)], woods: [(Int, Int)] = []) -> GameData {
        var rows = Array(repeating: Array(repeating: Character("P"), count: 18), count: 18)
        for (r, c) in water { rows[r][c] = "~" }
        for (r, c) in woods { rows[r][c] = "W" }
        let terrain = TerrainRules(legend: data.terrain.legend, rows: rows.map { String($0) })
        return GameData(replacingTerrain: terrain, of: data)
    }

    // The pier at cell (5, -1) covers array columns 14 and 15, rows 8 to 10 (3 tall), or columns 14 to 16, rows 8 and 9 turned.
    private func check(on d: GameData, rotation: Int = 0) throws {
        try Placement.check(Self.pier, anchor: GridPosition(column: 5, row: -1), rotation: rotation, in: city, data: d)
    }

    @Test("a pier with 2 of 6 on water fails, with 3 passes")
    func twoOfSix() throws {
        #expect(throws: PlacementError.terrain) { try check(on: map(water: [(8, 15), (9, 15)])) }
        try check(on: map(water: [(8, 15), (9, 15), (10, 15)]))
    }

    @Test("a pier wholly on plains fails")
    func noWater() throws {
        let a = try anchor(water: 0)
        #expect(throws: PlacementError.terrain) { try check("testpier", at: a) }
    }

    @Test("a land cell that is not plains fails even with 3 water tiles")
    func nonPlainsLand() throws {
        let water = [(8, 15), (9, 15), (10, 15)]
        try check(on: map(water: water))
        #expect(throws: PlacementError.terrain) { try check(on: map(water: water, woods: [(9, 14)])) }
    }

    @Test("rotation changes only the cell list: a turned pier is judged on its turned cells")
    func rotation() throws {
        #expect(throws: PlacementError.terrain) { try check(on: map(water: [(8, 15), (9, 15)]), rotation: 1) }
        try check(on: map(water: [(8, 15), (9, 15), (8, 16)]), rotation: 1)
    }

    @Test("a building without terrainRequired on water still fails")
    func houseOnWater() throws {
        let a = try anchor(water: 6)
        #expect(throws: PlacementError.terrain) { try check("house", at: a) }
    }

    @Test("terrainRequired decodes when absent and when given")
    func decoding() throws {
        #expect(T.realData.catalog.definition(for: "house")?.terrainRequired == nil)
        let share = try JSONDecoder().decode(TerrainShare.self, from: Data(#"{"terrain":"water","atLeast":0.5}"#.utf8))
        #expect(share.requiredCells(of: 6) == 3)
        #expect(share.requiredCells(of: 5) == 3)
    }
}

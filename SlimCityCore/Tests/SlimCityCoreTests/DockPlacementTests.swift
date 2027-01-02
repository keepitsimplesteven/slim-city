import Foundation
import Testing
@testable import SlimCityCore

/// R5.5, R12: the map reaches water by Hall level 3, so the Dock has a legal spot.
@Suite("Dock placement (R5.5, R12)")
struct DockPlacementTests {
    private let data = T.realData

    private func city(hallLevel: Int) -> CityState {
        var hall = T.building("hall", at: GridPosition(column: -2, row: -7))
        hall.upgradesOwned = hallLevel > 1 ? (2...hallLevel).map { "hall.\($0)" } : []
        return CityState(wallet: ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000), buildings: [hall])
    }

    /// Every anchor and turn where the real Dock may be placed at a Hall level.
    private func legalSpots(hallLevel: Int, in data: GameData) throws -> [(GridPosition, Int)] {
        let dock = try #require(data.catalog.definition(for: "dock"))
        let bounds = Grid.bounds(data.grid, hallLevel: hallLevel)
        var spots: [(GridPosition, Int)] = []
        for row in bounds.minRow...bounds.maxRow {
            for column in bounds.minColumn...bounds.maxColumn {
                for rotation in 0..<2 {
                    let anchor = GridPosition(column: column, row: row)
                    if (try? Placement.check(dock, anchor: anchor, rotation: rotation, in: city(hallLevel: hallLevel), data: data)) != nil {
                        spots.append((anchor, rotation))
                    }
                }
            }
        }
        return spots
    }

    @Test("at Hall level 3 a legal dock spot exists on the real map")
    func spotAtLevel3() throws {
        let spots = try legalSpots(hallLevel: 3, in: data)
        #expect(!spots.isEmpty)
        let dock = try #require(data.catalog.definition(for: "dock"))
        for (anchor, rotation) in spots {
            let cells = Grid.cells(dock.footprint, anchor: anchor, rotation: rotation)
            let tiles = data.terrainMap.tiles(under: cells)
            #expect(tiles.filter { $0 == .water }.count >= 3)
            #expect(tiles.filter { $0 != .water }.allSatisfy { $0 == .plains })
        }
    }

    @Test("the Dock is locked below Hall level 3")
    func lockedBelow3() throws {
        let dock = try #require(data.catalog.definition(for: "dock"))
        #expect(throws: PlacementError.locked(level: 3)) {
            try Placement.check(dock, anchor: GridPosition(column: 5, row: -1), rotation: 0, in: city(hallLevel: 2), data: data)
        }
    }

    @Test("the real data validates")
    func realDataValid() throws { try data.validate() }

    private func withRows(_ edit: (inout [[Character]]) -> Void) -> GameData {
        var rows = Array(repeating: Array(repeating: Character("P"), count: 18), count: 18)
        edit(&rows)
        return GameData(replacingTerrain: TerrainRules(legend: data.terrain.legend, rows: rows.map { String($0) }), of: data)
    }

    @Test("validate rejects an all-plains map")
    func allPlains() {
        let d = withRows { _ in }
        #expect(throws: GameDataError.noTerrainShareSpot(building: "dock")) { try d.validate() }
    }

    @Test("validate rejects a map with only two water tiles in the level 3 range")
    func twoWaterTiles() throws {
        // Array columns 14 and 15 are the last two inside the 14x14 grid; the water runs on to the edge.
        let d = withRows { rows in for c in 14...17 { rows[9][c] = "~" } }
        #expect(throws: GameDataError.noTerrainShareSpot(building: "dock")) { try d.validate() }
        #expect(try legalSpots(hallLevel: 3, in: d).isEmpty)
    }

    @Test("validate accepts a map where water fills three tiles of a pier inside the range")
    func threeWaterTiles() throws {
        let d = withRows { rows in
            for c in 14...17 { rows[9][c] = "~" }
            rows[8][15] = "~"
        }
        try d.validate()
        #expect(!(try legalSpots(hallLevel: 3, in: d)).isEmpty)
    }
}

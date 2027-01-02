import Foundation
import Testing
@testable import SlimCityCore

@Suite("Terrain map (R1, R1a, R9)")
struct TerrainTests {
    private let data = T.realData
    private let legend: [String: Terrain] = [
        "P": .plains, "W": .woods, "M": .mountains, "F": .fields, "~": .water,
    ]

    /// The bundled map with the rows replaced.
    private func map(_ rows: [String]) -> GameData {
        GameData(replacingTerrain: TerrainRules(legend: legend, rows: rows), of: data)
    }

    /// 18 rows of 18 plains, with chosen cells set. `cells` are (row, column) array indexes.
    private func plains(setting cells: [(Int, Int, Character)]) -> [String] {
        var grid = Array(repeating: Array(repeating: Character("P"), count: 18), count: 18)
        for (r, c, ch) in cells { grid[r][c] = ch }
        return grid.map { String($0) }
    }

    // MARK: lookup

    @Test("lookup at the corners, the center and outside the map")
    func lookup() throws {
        let rows = plains(setting: [(0, 0, "W"), (17, 17, "M"), (9, 9, "F")])
        let m = try TerrainMap(TerrainRules(legend: legend, rows: rows))
        #expect(m.side == 18)
        #expect(m.terrain(at: GridPosition(column: -9, row: -9)) == .woods)
        #expect(m.terrain(at: GridPosition(column: 8, row: 8)) == .mountains)
        #expect(m.terrain(at: GridPosition(column: 0, row: 0)) == .fields)
        #expect(m.terrain(at: GridPosition(column: 1, row: 0)) == .plains)
        #expect(m.terrain(at: GridPosition(column: 9, row: 0)) == nil)
        #expect(m.terrain(at: GridPosition(column: 0, row: -10)) == nil)
    }

    @Test("the first data row is the lowest row number")
    func rowOrder() throws {
        let rows = plains(setting: [(0, 5, "W")])
        let m = try TerrainMap(TerrainRules(legend: legend, rows: rows))
        #expect(m.terrain(at: GridPosition(column: -4, row: -9)) == .woods)
        #expect(m.terrain(at: GridPosition(column: -4, row: 8)) == .plains)
    }

    @Test("tiles(under:) lists the terrain of each cell in order")
    func tilesUnder() throws {
        let rows = plains(setting: [(9, 9, "F"), (9, 10, "W")])
        let m = try TerrainMap(TerrainRules(legend: legend, rows: rows))
        let cells = [GridPosition(column: 0, row: 0), GridPosition(column: 1, row: 0), GridPosition(column: 20, row: 0)]
        #expect(m.tiles(under: cells) == [.fields, .woods, nil])
    }

    // MARK: shape checks

    @Test("rows that are not square fail")
    func notSquare() {
        var rows = plains(setting: [])
        rows[3] = String(rows[3].dropLast())
        #expect(throws: GameDataError.terrainNotSquare(rows: 18)) { try map(rows).validate() }
    }

    @Test("a map smaller than the grid at the top Hall level fails")
    func wrongSize() {
        let rows = Array(repeating: String(repeating: "P", count: 16), count: 16)
        #expect(throws: GameDataError.terrainWrongSize(rows: 16, expected: 18)) { try map(rows).validate() }
    }

    @Test("a letter missing from the legend fails")
    func unknownLetter() {
        let rows = plains(setting: [(2, 2, "X")])
        #expect(throws: GameDataError.unknownTerrainLetter("X")) { try map(rows).validate() }
    }

    // MARK: water (R1a)

    @Test("one pool touching the edge passes")
    func waterOk() throws {
        // The pool also gives the Dock a spot at Hall level 3 (R5.5), so the whole file validates.
        let rows = plains(setting: [(5, 17, "~"), (5, 16, "~"), (6, 16, "~"), (9, 17, "~"), (9, 16, "~"), (9, 15, "~"), (9, 14, "~"), (8, 15, "~"), (10, 15, "~"), (8, 16, "~"), (7, 16, "~"), (7, 17, "~")])
        try map(rows).validate()
    }

    @Test("a map with no water passes")
    func noWater() throws {
        // Only the water rule: with no water at all the Dock has no spot (R5.5), which `validate()` refuses.
        try map(plains(setting: [])).terrainMap.validateWater()
    }

    @Test("two separate pools fail")
    func twoPools() {
        let rows = plains(setting: [(5, 17, "~"), (5, 16, "~"), (12, 17, "~"), (12, 16, "~")])
        #expect(throws: GameDataError.waterNotContiguous) { try map(rows).validate() }
    }

    @Test("a diagonal touch is not contiguous")
    func diagonalPools() {
        let rows = plains(setting: [(5, 17, "~"), (6, 16, "~")])
        #expect(throws: GameDataError.waterNotContiguous) { try map(rows).validate() }
    }

    @Test("a pool that does not touch the edge fails")
    func poolInland() {
        let rows = plains(setting: [(8, 8, "~"), (8, 9, "~")])
        #expect(throws: GameDataError.waterNotOnEdge) { try map(rows).validate() }
    }

    // MARK: the first layout

    @Test("no woods, mountains or fields tile stands alone (R1.5)")
    func clusters() {
        let m = data.terrainMap
        for terrain in [Terrain.woods, .mountains, .fields, .water] {
            let cells = m.cells(of: terrain)
            #expect(!cells.isEmpty, "\(terrain) is on the map")
            for cell in cells {
                #expect(cell.edgeNeighbors.contains(where: cells.contains), "\(terrain) at \(cell) stands alone")
            }
        }
    }

    @Test("the real layout keeps water outside the start grid")
    func waterOutsideStart() {
        let start = Grid.bounds(data.grid, hallLevel: 1)
        for cell in data.terrainMap.cells(of: .water) { #expect(!start.contains(cell), "water at \(cell) is in the start grid") }
    }

    @Test("the start grid holds a spot for the Hall, a Mill, a Quarry and a Farm on their own terrain")
    func startGridShapes() throws {
        let start = Grid.bounds(data.grid, hallLevel: 1)
        let m = data.terrainMap
        func fits(_ id: String, on terrain: Terrain, rotations: [Int] = [0, 1]) throws -> Bool {
            let def = try #require(data.catalog.definition(for: id))
            for rotation in rotations {
                for row in start.minRow...start.maxRow {
                    for column in start.minColumn...start.maxColumn {
                        let cells = Grid.cells(def.footprint, anchor: GridPosition(column: column, row: row), rotation: rotation)
                        if Grid.isInside(cells, start), cells.allSatisfy({ m.terrain(at: $0) == terrain }) { return true }
                    }
                }
            }
            return false
        }
        #expect(try fits("hall", on: .plains))
        #expect(try fits("house", on: .plains))
        #expect(try fits("mill", on: .woods))
        #expect(try fits("quarry", on: .mountains))
        #expect(try fits("farm", on: .fields))
    }

    @Test("the real data validates, and the Hall has a plains spot")
    func realValidates() throws {
        try data.validate()
        // A map with no plains in the start grid has no spot for the Hall.
        let start = Grid.bounds(data.grid, hallLevel: 1)
        var grid = plains(setting: [])
        for row in (start.minRow + 9)...(start.maxRow + 9) {
            for column in (start.minColumn + 9)...(start.maxColumn + 9) {
                var line = Array(grid[row]); line[column] = "W"; grid[row] = String(line)
            }
        }
        #expect(throws: GameDataError.hallHasNoPlainsSpot) { try map(grid).validate() }
    }

    // MARK: building fields (R2, R3, R6, R9)

    @Test("farm, mill and quarry list their terrain, bonus and connected effects")
    func buildingFields() throws {
        let farm = try #require(data.catalog.definition(for: "farm"))
        #expect(farm.allowedTerrain == [.plains, .fields])
        #expect(farm.terrainBonus == TerrainBonus(terrain: .fields, target: "food", perTile: 2))
        #expect(farm.connectedEffects.map(\.amount) == [Decimal(string: "1.5")!])
        let mill = try #require(data.catalog.definition(for: "mill"))
        #expect(mill.allowedTerrain == [.plains, .woods])
        #expect(mill.terrainBonus == TerrainBonus(terrain: .woods, target: "wood", perTile: 1))
        let quarry = try #require(data.catalog.definition(for: "quarry"))
        #expect(quarry.allowedTerrain == [.plains, .mountains])
        #expect(quarry.terrainBonus == TerrainBonus(terrain: .mountains, target: "stone", perTile: Decimal(string: "0.5")!))
        let bank = try #require(data.catalog.definition(for: "bank"))
        #expect(bank.connectedEffects.map(\.target) == ["gold"])
        #expect(bank.terrainBonus == nil)
    }

    @Test("only the Dock may stand on water, and only with half its footprint in it (R5.2)")
    func onlyDockOnWater() throws {
        for def in data.buildings where def.id != "dock" { #expect(!def.allowedTerrain.contains(.water), "\(def.id)") }
        let dock = try #require(data.catalog.definition(for: "dock"))
        #expect(dock.allowedTerrain == [.water, .plains])
        #expect(dock.terrainRequired == TerrainShare(terrain: .water, atLeast: Decimal(string: "0.5")!))
        #expect(dock.footprint == Footprint(w: 2, h: 3))
        #expect(dock.unlockLevel == 3 && dock.featureId == "dock" && dock.workerCapacity == 0)
        #expect(dock.baseCost == ResourceBundle(wood: 60, stone: 12, gold: 90))
    }

    @Test("the road: 1x1, plains, instant, 3 wood at 1.1x, unlocks at Hall level 2")
    func road() throws {
        let road = try #require(data.catalog.definition(for: "road"))
        #expect(road.footprint == Footprint(w: 1, h: 1))
        #expect(road.allowedTerrain == [.plains])
        #expect(road.instantBuild)
        #expect(road.baseCost == ResourceBundle(wood: 3))
        #expect(road.costGrowth == Decimal(string: "1.1")!)
        #expect(road.unlockLevel == 2)
        #expect(road.effects.isEmpty && road.upgrades.isEmpty)
    }

    @Test("a building written without the new fields gets the defaults")
    func oldStyleBuilding() throws {
        let json = """
        {"id":"x","displayName":"X","modelName":"x","footprint":{"w":1,"h":1},"baseCost":{"wood":1},
         "unlockLevel":1,"workerCapacity":0,"effects":[],"upgrades":[],"featureId":null,
         "art":{"piecesPerTileSide":2,"parts":[],"stages":[[],[],[],[]]}}
        """
        let def = try JSONDecoder().decode(BuildingDefinition.self, from: Data(json.utf8))
        #expect(def.allowedTerrain == [.plains])
        #expect(def.terrainBonus == nil)
        #expect(def.connectedEffects.isEmpty)
        #expect(!def.instantBuild)
    }

    @Test("a terrainBonus with a negative amount or an unknown resource fails")
    func badBonus() {
        let farm = data.catalog.definition(for: "farm")!
        func with(_ bonus: TerrainBonus) -> GameData {
            let changed = BuildingDefinition(
                id: farm.id, displayName: farm.displayName, footprint: farm.footprint, baseCost: farm.baseCost,
                unlockLevel: farm.unlockLevel, effects: farm.effects, art: farm.art,
                allowedTerrain: farm.allowedTerrain, terrainBonus: bonus)
            return GameData(replacingBuildings: data.buildings.map { $0.id == farm.id ? changed : $0 }, of: data)
        }
        #expect(throws: GameDataError.invalidTerrainBonus(building: "farm")) {
            try with(TerrainBonus(terrain: .fields, target: "food", perTile: -1)).validate()
        }
        #expect(throws: GameDataError.invalidTerrainBonus(building: "farm")) {
            try with(TerrainBonus(terrain: .fields, target: "mana", perTile: 1)).validate()
        }
    }

    @Test("a connection root that is not a building fails")
    func badRoot() {
        let d = data
        let changed = GameData(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: d.construction, people: d.people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: d.buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: d.hooks,
            terrain: d.terrain, connection: ConnectionRules(root: "castle"))
        #expect(throws: GameDataError.unknownConnectionRoot("castle")) { try changed.validate() }
    }
}

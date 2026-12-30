import Foundation
import Testing
@testable import SlimCityCore

/// R2: where buildings may stand. Uses the real terrain layout.
@Suite("Placement on terrain (R2)")
struct PlacementTerrainTests {
    private let data = T.realData
    private var map: TerrainMap { data.terrainMap }

    /// A city with a level 2 Hall on plains, so level 2 buildings are unlocked and the grid is 12x12.
    private func city(level: Int = 2) -> CityState {
        var hall = T.building("hall", at: GridPosition(column: 1, row: -1))
        hall.upgradesOwned = (2...level).map { "hall.\($0)" }
        return CityState(wallet: ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000), buildings: [hall])
    }

    private func definition(_ id: String) throws -> BuildingDefinition {
        try #require(data.catalog.definition(for: id))
    }

    /// The first anchor in the level 2 grid whose footprint terrain satisfies `matches`, away from the Hall.
    private func anchor(_ id: String, level: Int = 2, matches: ([Terrain?]) -> Bool) throws -> GridPosition {
        let def = try definition(id)
        let bounds = Grid.bounds(data.grid, hallLevel: level)
        let hallCells = Grid.cells(try definition("hall").footprint, anchor: GridPosition(column: 1, row: -1), rotation: 0)
        for row in bounds.minRow...bounds.maxRow {
            for column in bounds.minColumn...bounds.maxColumn {
                let anchor = GridPosition(column: column, row: row)
                let cells = Grid.cells(def.footprint, anchor: anchor, rotation: 0)
                guard Grid.isInside(cells, bounds), !Grid.overlap(cells, hallCells) else { continue }
                if matches(map.tiles(under: cells)) { return anchor }
            }
        }
        throw Skip("no anchor found")
    }

    private struct Skip: Error { let reason: String; init(_ r: String) { reason = r } }

    private func check(_ id: String, at anchor: GridPosition, rotation: Int = 0, level: Int = 2) throws {
        try Placement.check(try definition(id), anchor: anchor, rotation: rotation, in: city(level: level), data: data)
    }

    private func count(_ terrain: Terrain, in tiles: [Terrain?]) -> Int { tiles.filter { $0 == terrain }.count }

    @Test("a House wholly on woods is refused")
    func houseOnWoods() throws {
        let a = try anchor("house") { $0.allSatisfy { $0 == .woods } }
        #expect(throws: PlacementError.terrain) { try check("house", at: a) }
    }

    @Test("a House touching one woods tile is refused")
    func houseTouchingWoods() throws {
        let a = try anchor("house") { count(.woods, in: $0) == 1 && count(.plains, in: $0) == 3 }
        #expect(throws: PlacementError.terrain) { try check("house", at: a) }
    }

    @Test("a House on plains is allowed")
    func houseOnPlains() throws {
        let a = try anchor("house") { $0.allSatisfy { $0 == .plains } }
        try check("house", at: a)
    }

    @Test("a Lumber mill on mixed plains and woods is allowed, and on plains alone too")
    func millMixed() throws {
        let mixed = try anchor("mill") { count(.woods, in: $0) > 0 && count(.plains, in: $0) > 0 && count(.woods, in: $0) + count(.plains, in: $0) == $0.count }
        try check("mill", at: mixed)
        let plain = try anchor("mill") { $0.allSatisfy { $0 == .plains } }
        try check("mill", at: plain)
        let woods = try anchor("mill") { $0.allSatisfy { $0 == .woods } }
        try check("mill", at: woods)
    }

    @Test("a Lumber mill touching a mountain tile is refused")
    func millOnMountain() throws {
        let a = try anchor("mill") { count(.mountains, in: $0) == 1 }
        #expect(throws: PlacementError.terrain) { try check("mill", at: a) }
    }

    @Test("a Quarry is allowed on mountains and plains, and refused on woods")
    func quarry() throws {
        try check("quarry", at: try anchor("quarry") { $0.allSatisfy { $0 == .mountains } })
        try check("quarry", at: try anchor("quarry") { $0.allSatisfy { $0 == .plains } })
        let wood = try anchor("quarry") { count(.woods, in: $0) > 0 }
        #expect(throws: PlacementError.terrain) { try check("quarry", at: wood) }
    }

    @Test("a Farm is allowed on plains and fields, and refused on woods")
    func farm() throws {
        try check("farm", at: try anchor("farm") { $0.allSatisfy { $0 == .fields } })
        try check("farm", at: try anchor("farm") { $0.allSatisfy { $0 == .plains } })
        try check("farm", at: try anchor("farm") { count(.fields, in: $0) > 0 && count(.plains, in: $0) > 0 && count(.fields, in: $0) + count(.plains, in: $0) == $0.count })
        let wood = try anchor("farm") { count(.woods, in: $0) > 0 }
        #expect(throws: PlacementError.terrain) { try check("farm", at: wood) }
    }

    @Test("a road is allowed on plains only")
    func road() throws {
        try check("road", at: try anchor("road", level: 5) { $0 == [.plains] }, level: 5)
        for terrain in [Terrain.woods, .mountains, .fields, .water] {
            let a = try anchor("road", level: 5) { $0 == [terrain] }
            #expect(throws: PlacementError.terrain) { try check("road", at: a, level: 5) }
        }
    }

    @Test("the Hall cannot be placed on fields")
    func hallOnFields() throws {
        var s = CityState(wallet: .zero, buildings: [])
        s.wallet = ResourceBundle(wood: 100, gold: 100)
        let hall = try definition("hall")
        let bad = GridPosition(column: -4, row: 1)
        #expect(map.tiles(under: Grid.cells(hall.footprint, anchor: bad, rotation: 0)).allSatisfy { $0 == .fields })
        #expect(throws: PlacementError.terrain) {
            try Placement.check(hall, anchor: bad, rotation: 0, in: s, data: data, mode: .instant)
        }
    }

    @Test("bounds are checked before terrain, and terrain before overlap")
    func order() throws {
        #expect(throws: PlacementError.outOfBounds) { try check("house", at: GridPosition(column: 40, row: 40)) }
        let wood = try anchor("house") { $0.allSatisfy { $0 == .woods } }
        var s = city()
        s.buildings.append(T.building("house", at: wood))
        #expect(throws: PlacementError.terrain) {
            try Placement.check(try definition("house"), anchor: wood, rotation: 0, in: s, data: data)
        }
    }

    @Test("a move onto bad terrain throws and leaves the city unchanged")
    func moveRefused() throws {
        let ok = try anchor("house") { $0.allSatisfy { $0 == .plains } }
        let bad = try anchor("house") { $0.allSatisfy { $0 == .woods } }
        let house = T.building("house", at: ok)
        var s = city()
        s.buildings.append(house)
        #expect(throws: PlacementError.terrain) {
            try ConstructionEngine.move(house.id, to: bad, in: s, data: data)
        }
        #expect(s.building(house.id)?.anchor == ok)
    }

    @Test("a turn onto bad terrain throws")
    func rotateRefused() throws {
        // A 2x3 mill with plains on its right turn and a mountain tile on its turned footprint.
        let def = try definition("mill")
        let bounds = Grid.bounds(data.grid, hallLevel: 2)
        var found: GridPosition?
        search: for row in bounds.minRow...bounds.maxRow {
            for column in bounds.minColumn...bounds.maxColumn {
                let a = GridPosition(column: column, row: row)
                let now = Grid.cells(def.footprint, anchor: a, rotation: 0)
                let turned = Grid.cells(def.footprint, anchor: a, rotation: 1)
                guard Grid.isInside(now, bounds), Grid.isInside(turned, bounds) else { continue }
                let nowOk = map.tiles(under: now).allSatisfy { $0 == .plains || $0 == .woods }
                let turnedBad = map.tiles(under: turned).contains(.mountains)
                if nowOk, turnedBad, !Grid.overlap(turned, Grid.cells(try definition("hall").footprint, anchor: GridPosition(column: 1, row: -1), rotation: 0)),
                   !Grid.overlap(now, Grid.cells(try definition("hall").footprint, anchor: GridPosition(column: 1, row: -1), rotation: 0)) {
                    found = a
                    break search
                }
            }
        }
        let a = try #require(found)
        let mill = T.building("mill", at: a)
        var s = city()
        s.buildings.append(mill)
        #expect(throws: PlacementError.terrain) { try ConstructionEngine.rotate(mill.id, in: s, data: data) }
    }

    @Test("upgrades do not check terrain")
    func upgradeIgnoresTerrain() throws {
        var s = city()
        let a = try anchor("farm") { $0.allSatisfy { $0 == .plains } }
        let farm = T.building("farm", at: a)
        s.buildings.append(farm)
        _ = try Placement.checkUpgrade(buildingID: farm.id, in: s, data: data)
    }
}

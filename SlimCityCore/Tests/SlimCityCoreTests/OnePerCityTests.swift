import Foundation
import Testing
@testable import SlimCityCore

/// R1.4: one Mission board, one Marketplace and one Dock per city.
@Suite("One per city (R1.4)")
struct OnePerCityTests {
    private let data = T.realData

    private func city(_ extra: PlacedBuilding...) -> CityState {
        var hall = T.building("hall", at: GridPosition(column: -2, row: -7))
        hall.upgradesOwned = ["hall.2", "hall.3", "hall.4", "hall.5"].filter { data.catalog.definition(for: "hall")?.upgrade($0) != nil }
        return CityState(
            wallet: ResourceBundle(food: 5000, wood: 5000, stone: 5000, gold: 5000), buildings: [hall] + extra)
    }

    /// The first anchor and turn where `id` passes every check in `state`.
    private func spot(_ id: String, in state: CityState) throws -> (GridPosition, Int)? {
        let def = try #require(data.catalog.definition(for: id))
        let b = Grid.bounds(data.grid, hallLevel: state.hallLevel)
        for row in b.minRow...b.maxRow {
            for column in b.minColumn...b.maxColumn {
                for rotation in 0..<2 {
                    let anchor = GridPosition(column: column, row: row)
                    if (try? Placement.check(def, anchor: anchor, rotation: rotation, in: state, data: data)) != nil {
                        return (anchor, rotation)
                    }
                }
            }
        }
        return nil
    }

    private func place(_ id: String, in state: CityState) throws -> ConstructionResult {
        let s = try #require(try spot(id, in: state))
        return try ConstructionEngine.place(id, anchor: s.0, rotation: s.1, in: state, data: data)
    }

    @Test("the flag is set on board, market and dock only", arguments: ["board", "market", "dock"])
    func flagged(id: String) {
        #expect(data.catalog.definition(for: id)?.maxPerCity == 1)
    }

    @Test("other buildings have no limit")
    func unflagged() {
        for def in data.buildings where !["board", "market", "dock"].contains(def.id) {
            #expect(def.maxPerCity == nil, "\(def.id)")
        }
    }

    @Test("a second one is refused", arguments: ["board", "market", "dock"])
    func secondRefused(id: String) throws {
        let first = try place(id, in: city())
        let def = try #require(data.catalog.definition(for: id))
        #expect(throws: PlacementError.limitReached) {
            try Placement.check(def, anchor: GridPosition(column: 0, row: 0), rotation: 0, in: first.state, data: data)
        }
        #expect(throws: PlacementError.limitReached) {
            _ = try ConstructionEngine.place(id, anchor: GridPosition(column: 0, row: 0), in: first.state, data: data)
        }
    }

    @Test("a scaffold counts, and deleting it frees the slot")
    func scaffoldCountsThenDelete() throws {
        let first = try place("market", in: city())
        let placed = try #require(first.state.buildings.first { $0.definitionID == "market" })
        #expect(placed.status == .scaffold)
        let def = try #require(data.catalog.definition(for: "market"))
        #expect(throws: PlacementError.limitReached) {
            try Placement.check(def, anchor: GridPosition(column: 0, row: 0), rotation: 0, in: first.state, data: data)
        }
        let deleted = try ConstructionEngine.delete(placed.id, in: first.state, data: data)
        _ = try place("market", in: deleted.state)
    }

    @Test("moving the only one is not blocked by the limit")
    func moveIgnoresLimit() throws {
        let first = try place("board", in: city())
        let placed = try #require(first.state.buildings.first { $0.definitionID == "board" })
        let def = try #require(data.catalog.definition(for: "board"))
        let s = try #require(try spot("board", in: deleted(placed.id, first.state)))
        try Placement.check(def, anchor: s.0, rotation: s.1, in: first.state, data: data, ignoring: placed.id)
    }

    private func deleted(_ id: UUID, _ state: CityState) throws -> CityState {
        try ConstructionEngine.delete(id, in: state, data: data).state
    }

    @Test("other buildings are unaffected by a placed board")
    func othersUnaffected() throws {
        let first = try place("board", in: city())
        _ = try place("house", in: first.state)
        _ = try place("house", in: try place("house", in: first.state).state)
    }

    @Test("a one-per-city building does not block a different one-per-city building")
    func differentKinds() throws {
        let first = try place("board", in: city())
        _ = try place("market", in: first.state)
    }

    @Test("maxPerCity defaults to no limit when absent from the data")
    func decodeDefault() throws {
        let json = #"""
        {"id":"x","displayName":"X","footprint":{"w":1,"h":1},"baseCost":{},"unlockLevel":1,
         "workerCapacity":0,"effects":[],"upgrades":[],"art":{"piecesPerTileSide":2,"parts":[],"stages":[[],[],[],[]]}}
        """#
        let def = try JSONDecoder().decode(BuildingDefinition.self, from: Data(json.utf8))
        #expect(def.maxPerCity == nil)
    }
}

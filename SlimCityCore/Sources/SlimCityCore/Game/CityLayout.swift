import Foundation

/// What the layout of a city gives its buildings (R3, R5): how many footprint
/// tiles sit on each producer's terrain, and which buildings are connected to
/// the root. Worked out from a `CityState` and the data file each time. Never
/// saved. The state at any past time rebuilds it, so the timed log prices it.
public struct CityLayout: Equatable, Sendable {
    /// Footprint tiles on the terrain named by the building's `terrainBonus`.
    /// Present for every building that has a `terrainBonus`, whatever its status.
    public let matchingTiles: [UUID: Int]
    /// Buildings joined to the root by a chain of road tiles (R5.3). The root is in it.
    public let connected: Set<UUID>

    public init(matchingTiles: [UUID: Int], connected: Set<UUID>) {
        self.matchingTiles = matchingTiles
        self.connected = connected
    }

    /// No terrain bonuses and nothing connected.
    public static let empty = CityLayout(matchingTiles: [:], connected: [])

    public static func make(_ state: CityState, data: GameData) -> CityLayout {
        let catalog = data.catalog
        let map = data.terrainMap

        var footprints: [UUID: [GridPosition]] = [:]
        var matching: [UUID: Int] = [:]
        for building in state.buildings {
            guard let def = catalog.definition(for: building.definitionID) else { continue }
            let cells = Grid.cells(def.footprint, anchor: building.anchor, rotation: building.rotation)
            footprints[building.id] = cells
            if let bonus = def.terrainBonus {
                matching[building.id] = cells.filter { map.terrain(at: $0) == bonus.terrain }.count
            }
        }

        // Road tiles are the cells of open buildings. A scaffold carries no connection.
        let open = state.buildings.filter { $0.status == .open && footprints[$0.id] != nil }
        var roadTiles = Set<GridPosition>()
        for building in open { roadTiles.formUnion(footprints[building.id] ?? []) }

        var visited = Set<GridPosition>()
        if let root = open.first(where: { $0.definitionID == data.connection.root }) {
            var queue = footprints[root.id] ?? []
            visited = Set(queue)
            while let cell = queue.popLast() {
                for next in cell.edgeNeighbors where roadTiles.contains(next) && visited.insert(next).inserted {
                    queue.append(next)
                }
            }
        }
        let connected = Set(open.filter { building in
            (footprints[building.id] ?? []).contains(where: visited.contains)
        }.map(\.id))

        return CityLayout(matchingTiles: matching, connected: connected)
    }
}

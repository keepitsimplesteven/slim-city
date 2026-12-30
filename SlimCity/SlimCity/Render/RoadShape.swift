import Foundation
import SlimCityCore

/// Picks the road model and turn for a road tile from its four edge neighbors,
/// so a road bends, splits and crosses on its own as it is built.
///
/// A neighbor counts when it is another road or any tile of an open building,
/// the same tiles that carry a connection in `CityLayout` (R5). Directions are
/// in grid space: north is row - 1, east is column + 1. `turnDegrees` turns the
/// model about +Y, the same way the art layouts turn pieces. The table matches
/// `scripts/road_shapes.py`, which reads it from the models themselves.
public enum RoadShape {
    /// The building id that is drawn as a road.
    public static let roadID = "road"

    public struct Pick: Equatable, Sendable {
        public let modelName: String
        public let turnDegrees: Int
        public init(_ modelName: String, _ turnDegrees: Int) {
            self.modelName = modelName
            self.turnDegrees = turnDegrees
        }
    }

    /// Every road model, so the renderer can load them up front.
    public static let modelNames = ["road", "road_end", "road_corner", "road_t", "road_cross"]

    /// The model for a tile with road on the given sides.
    public static func pick(north: Bool, east: Bool, south: Bool, west: Bool) -> Pick {
        switch (north, east, south, west) {
        case (false, false, false, false): return Pick("road_end", 0)
        case (false, false, true, false): return Pick("road_end", 0)
        case (false, true, false, false): return Pick("road_end", 90)
        case (true, false, false, false): return Pick("road_end", 180)
        case (false, false, false, true): return Pick("road_end", 270)
        case (true, false, true, false): return Pick("road", 0)
        case (false, true, false, true): return Pick("road", 90)
        case (false, true, true, false): return Pick("road_corner", 0)
        case (true, true, false, false): return Pick("road_corner", 90)
        case (true, false, false, true): return Pick("road_corner", 180)
        case (false, false, true, true): return Pick("road_corner", 270)
        case (false, true, true, true): return Pick("road_t", 0)
        case (true, true, true, false): return Pick("road_t", 90)
        case (true, true, false, true): return Pick("road_t", 180)
        case (true, false, true, true): return Pick("road_t", 270)
        case (true, true, true, true): return Pick("road_cross", 0)
        }
    }

    /// The model for the road at `cell`, given every tile a road may join.
    public static func pick(at cell: GridPosition, joins: Set<GridPosition>) -> Pick {
        pick(north: joins.contains(GridPosition(column: cell.column, row: cell.row - 1)),
             east: joins.contains(GridPosition(column: cell.column + 1, row: cell.row)),
             south: joins.contains(GridPosition(column: cell.column, row: cell.row + 1)),
             west: joins.contains(GridPosition(column: cell.column - 1, row: cell.row)))
    }

    /// The tiles a road joins: other roads and the tiles of open buildings.
    /// A scaffold does not count, like in `CityLayout`.
    public static func joinTiles(_ state: CityState, catalog: BuildingCatalog) -> Set<GridPosition> {
        var tiles = Set<GridPosition>()
        for b in state.buildings where b.status == .open || b.definitionID == roadID {
            guard let def = catalog.definition(for: b.definitionID) else { continue }
            tiles.formUnion(Grid.cells(def.footprint, anchor: b.anchor, rotation: b.rotation))
        }
        return tiles
    }
}

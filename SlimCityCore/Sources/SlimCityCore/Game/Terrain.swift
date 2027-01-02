import Foundation

/// The type of one map tile (R1, R1a). Static: terrain never changes in play.
public enum Terrain: String, Codable, Sendable, CaseIterable, Hashable {
    case plains, woods, mountains, fields, water
}

/// The terrain block of `game-data.json`: one letter per tile, and what each letter means.
public struct TerrainRules: Equatable, Codable, Sendable {
    /// Letter to terrain, such as `"P"` to plains.
    public let legend: [String: Terrain]
    /// Square rows of letters, lowest row number first (the first line is the
    /// lowest `GridPosition.row`). Each row runs from the lowest column.
    public let rows: [String]

    public init(legend: [String: Terrain], rows: [String]) {
        self.legend = legend
        self.rows = rows
    }
}

/// The fixed terrain map, in the same centered cell coordinates as the building
/// grid (R1.2). A side of 18 covers cells `-9...8` on each axis.
public struct TerrainMap: Equatable, Sendable {
    public let side: Int
    /// `[row][column]`, from the lowest cell.
    private let tiles: [[Terrain]]

    /// Builds the map and checks the shape (R9.1). Throws a `GameDataError`.
    public init(_ rules: TerrainRules) throws {
        let side = rules.rows.count
        guard side > 0, rules.rows.allSatisfy({ $0.count == side }) else {
            throw GameDataError.terrainNotSquare(rows: rules.rows.count)
        }
        var tiles: [[Terrain]] = []
        for row in rules.rows {
            var line: [Terrain] = []
            for letter in row {
                guard let terrain = rules.legend[String(letter)] else {
                    throw GameDataError.unknownTerrainLetter(String(letter))
                }
                line.append(terrain)
            }
            tiles.append(line)
        }
        self.side = side
        self.tiles = tiles
    }

    private init(side: Int, tiles: [[Terrain]]) {
        self.side = side
        self.tiles = tiles
    }

    /// A map with no tiles. Every lookup is nil.
    public static let empty = TerrainMap(side: 0, tiles: [])

    /// The offset from a cell coordinate to an array index.
    private var half: Int { side / 2 }

    /// The terrain under a cell, or nil outside the map.
    public func terrain(at cell: GridPosition) -> Terrain? {
        let r = cell.row + half, c = cell.column + half
        guard tiles.indices.contains(r), tiles[r].indices.contains(c) else { return nil }
        return tiles[r][c]
    }

    /// The terrain under each cell, in order. Nil for a cell outside the map.
    public func tiles(under cells: [GridPosition]) -> [Terrain?] {
        cells.map { terrain(at: $0) }
    }

    /// Every cell of the map with its terrain.
    public var allCells: [(cell: GridPosition, terrain: Terrain)] {
        var out: [(GridPosition, Terrain)] = []
        for (r, line) in tiles.enumerated() {
            for (c, terrain) in line.enumerated() {
                out.append((GridPosition(column: c - half, row: r - half), terrain))
            }
        }
        return out
    }

    /// The cells of one terrain type.
    public func cells(of terrain: Terrain) -> Set<GridPosition> {
        Set(allCells.filter { $0.terrain == terrain }.map(\.cell))
    }

    /// True when the cell is on the outer edge of the map.
    public func isOnEdge(_ cell: GridPosition) -> Bool {
        let low = -half, high = side - half - 1
        return cell.column == low || cell.column == high || cell.row == low || cell.row == high
    }

    /// Checks R1a.2: any water forms one group joined by shared edges, and at
    /// least one water tile is on the map's edge. No water at all passes.
    public func validateWater() throws {
        let water = cells(of: .water)
        guard let start = water.first else { return }
        var seen: Set<GridPosition> = [start]
        var queue = [start]
        while let cell = queue.popLast() {
            for next in cell.edgeNeighbors where water.contains(next) && seen.insert(next).inserted {
                queue.append(next)
            }
        }
        if seen.count != water.count { throw GameDataError.waterNotContiguous }
        if !water.contains(where: isOnEdge) { throw GameDataError.waterNotOnEdge }
    }
}

/// What a building earns from the terrain it stands on (R3). Replaces its flat add.
public struct TerrainBonus: Equatable, Codable, Sendable, Hashable {
    public let terrain: Terrain
    /// A resource id.
    public let target: String
    /// Added once for each footprint tile on `terrain`.
    public let perTile: Decimal

    public init(terrain: Terrain, target: String, perTile: Decimal) {
        self.terrain = terrain
        self.target = target
        self.perTile = perTile
    }
}

/// A minimum share of a footprint that must stand on one terrain (R5.2).
public struct TerrainShare: Equatable, Codable, Sendable, Hashable {
    public let terrain: Terrain
    public let atLeast: Decimal

    public init(terrain: Terrain, atLeast: Decimal) {
        self.terrain = terrain
        self.atLeast = atLeast
    }

    /// `ceil(atLeast x cellCount)`: 3 of 6 at one half.
    public func requiredCells(of cellCount: Int) -> Int {
        var exact = atLeast * Decimal(cellCount)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .up)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

/// Where connections run to (R6.5).
public struct ConnectionRules: Equatable, Codable, Sendable {
    /// The building id every connection runs to. The Village Hall.
    public let root: String

    public init(root: String) { self.root = root }
}

import Foundation
import SlimCityCore

/// Which Kenney models draw a terrain cell: a ground tile, maybe a detail set
/// (trees, rocks, dirt) and a turn. Picked from a fixed hash of the cell, so a
/// cell looks the same on every launch and the map does not look tiled.
///
/// The models come from `scripts/gen_layouts.py` (`terrain()`). Their tops are
/// at y = 0, where buildings stand. Water has no model: the scene draws it flat.
/// `scripts/render_terrain.py` uses the same hash and weights for its preview.
public enum TerrainLook {
    public struct Pick: Equatable, Sendable {
        public let ground: String?
        public let detail: String?
        public let turnDegrees: Int
    }

    /// Detail sets per terrain, with their share out of 100. What is left over is no detail.
    static let details: [Terrain: [(String, Int)]] = [
        .plains: [("detail_plains_1", 7), ("detail_plains_2", 7), ("detail_plains_3", 6)],
        .woods: [("detail_woods_1", 30), ("detail_woods_2", 25), ("detail_woods_3", 30), ("detail_woods_4", 15)],
        .fields: [("detail_fields_1", 6)],                       // fields stay mostly bare
        .mountains: [("detail_mountains_1", 35), ("detail_mountains_2", 25), ("detail_mountains_3", 15),
                     ("detail_mountains_4", 25)],
        .water: [],
    ]

    static func ground(for terrain: Terrain) -> String? {
        switch terrain {
        case .plains: return "ground_plains"
        case .woods: return "ground_woods"               // darker grass
        case .fields: return "ground_fields"
        case .mountains: return "ground_mountains"
        case .water: return nil
        }
    }

    /// Every terrain model, so the renderer can load them up front.
    public static var modelNames: [String] {
        ["ground_plains", "ground_woods", "ground_fields", "ground_mountains"] + details.values.flatMap { $0.map(\.0) }
    }

    /// A fixed, well-mixed number for a cell.
    static func hash(_ cell: GridPosition) -> UInt32 {
        var h = UInt32(truncatingIfNeeded: (cell.column &* 73_856_093) ^ (cell.row &* 19_349_663))
        h ^= h >> 13
        h = h &* 0x5BD1_E995
        h ^= h >> 15
        return h
    }

    public static func pick(_ terrain: Terrain, at cell: GridPosition) -> Pick {
        let h = hash(cell)
        let turn = Int(h & 3) * 90
        var roll = Int((h >> 2) % 100)
        var chosen: String?
        for (name, share) in details[terrain] ?? [] {
            if roll < share { chosen = name; break }
            roll -= share
        }
        return Pick(ground: ground(for: terrain), detail: chosen, turnDegrees: turn)
    }
}

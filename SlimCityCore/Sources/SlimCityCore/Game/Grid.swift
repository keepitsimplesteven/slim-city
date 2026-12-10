/// The playable area: inclusive cell ranges on each axis.
public struct GridBounds: Equatable, Sendable {
    public let minColumn: Int
    public let maxColumn: Int
    public let minRow: Int
    public let maxRow: Int

    public func contains(_ cell: GridPosition) -> Bool {
        (minColumn...maxColumn).contains(cell.column) && (minRow...maxRow).contains(cell.row)
    }

    public var side: Int { maxColumn - minColumn + 1 }
}

/// Grid geometry (R9). Cells are centered on (0, 0) and may be negative.
public enum Grid {
    /// Side length at a Hall level: `start + 2 x growth x (L - 1)`. Below
    /// level 1 counts as level 1, so the first Hall can be placed.
    public static func side(_ rules: GridRules, hallLevel: Int) -> Int {
        rules.start + 2 * rules.growthPerLevel * (max(1, hallLevel) - 1)
    }

    /// Bounds run from `-side/2` to `side/2 - 1`. Growth adds a ring, so a
    /// larger level contains every cell of a smaller one.
    public static func bounds(_ rules: GridRules, hallLevel: Int) -> GridBounds {
        let side = side(rules, hallLevel: hallLevel)
        let low = -(side / 2)
        return GridBounds(minColumn: low, maxColumn: low + side - 1, minRow: low, maxRow: low + side - 1)
    }

    /// Width and height after rotation. An odd number of quarter turns swaps them.
    public static func size(_ footprint: Footprint, rotation: Int) -> (w: Int, h: Int) {
        rotation % 2 == 0 ? (footprint.w, footprint.h) : (footprint.h, footprint.w)
    }

    /// The cells covered: `anchor + (0..<w, 0..<h)` after rotation.
    public static func cells(_ footprint: Footprint, anchor: GridPosition, rotation: Int) -> [GridPosition] {
        let (w, h) = size(footprint, rotation: rotation)
        return (0..<h).flatMap { r in
            (0..<w).map { c in GridPosition(column: anchor.column + c, row: anchor.row + r) }
        }
    }

    public static func overlap(_ a: [GridPosition], _ b: [GridPosition]) -> Bool {
        !Set(a).isDisjoint(with: b)
    }

    public static func isInside(_ cells: [GridPosition], _ bounds: GridBounds) -> Bool {
        cells.allSatisfy(bounds.contains)
    }
}

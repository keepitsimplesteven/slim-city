import Foundation
import simd
import SlimCityCore

/// Pure mapping between integer `GridPosition`s and world-space coordinates on
/// the ground plane. Split out of the live scene so the math can be tested
/// headlessly.
///
/// Cells are centered on (0, 0) and may be negative (R9.2), so growing the grid
/// never moves a building. The mapper is built from the current `GridBounds`.
/// The world origin sits at the middle of the bounds, so the camera frames the
/// board symmetrically. A cell's world position is its center. `column` runs
/// along +X and `row` along +Z. "Isometric" comes from the camera angle, not
/// from skewing these coordinates, so the mapping is exactly invertible.
public struct IsometricGridMapper: Equatable, Sendable {
    public let bounds: GridBounds
    /// World-space edge length of one square tile.
    public let tileSize: Double

    public init(bounds: GridBounds, tileSize: Double = 1.0) {
        self.bounds = bounds
        self.tileSize = tileSize > 0 ? tileSize : 1.0
    }

    /// The middle of the bounds in cell units (between cells when the side is even).
    private var middle: SIMD2<Double> {
        SIMD2(
            Double(bounds.minColumn + bounds.maxColumn) / 2,
            Double(bounds.minRow + bounds.maxRow) / 2)
    }

    /// The world-space (x, z) center of a cell.
    public func worldCenter(of position: GridPosition) -> SIMD2<Double> {
        SIMD2(
            (Double(position.column) - middle.x) * tileSize,
            (Double(position.row) - middle.y) * tileSize)
    }

    /// The world-space center of a footprint of `w` x `h` cells from its corner.
    public func worldCenter(anchor: GridPosition, width w: Int, height h: Int) -> SIMD2<Double> {
        let corner = worldCenter(of: anchor)
        return SIMD2(corner.x + Double(w - 1) * tileSize / 2, corner.y + Double(h - 1) * tileSize / 2)
    }

    /// The cell whose center is nearest a world point. It may be off the grid.
    public func nearestCell(toWorld world: SIMD2<Double>) -> GridPosition {
        GridPosition(
            column: Int((world.x / tileSize + middle.x).rounded()),
            row: Int((world.y / tileSize + middle.y).rounded()))
    }

    /// The in-bounds cell at a world point, or nil. The tap hit test uses this.
    public func gridPosition(atWorld world: SIMD2<Double>) -> GridPosition? {
        let cell = nearestCell(toWorld: world)
        return bounds.contains(cell) ? cell : nil
    }
}

import Foundation
import RealityKit
import SlimCityCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The terrain under the city (R1.3). The whole map is drawn from the start, in
/// the same world coordinates as the buildings. A tile outside the Hall grid is
/// drawn too, and the edge marker shows where building stops.
///
/// SLOT ONLY. The colors below are flat placeholders so the map can be read.
/// The look is the owner's: swap `placeholderMaterial` for real materials, or
/// give `build` another material function. Nothing here decides a style.
@MainActor
enum TerrainLayer {
    /// Plains keep the ground color the scene used before terrain, so a city that
    /// stands on plains looks as it did.
    static func placeholderMaterial(for terrain: Terrain) -> SimpleMaterial {
        let color: PlatformColor
        switch terrain {
        case .plains: color = PlatformColor(red: 0x3B / 255, green: 0x9C / 255, blue: 0x74 / 255, alpha: 1)
        case .woods: color = PlatformColor(red: 0.13, green: 0.40, blue: 0.22, alpha: 1)
        case .mountains: color = PlatformColor(red: 0.50, green: 0.50, blue: 0.52, alpha: 1)
        case .fields: color = PlatformColor(red: 0.80, green: 0.72, blue: 0.30, alpha: 1)
        case .water: color = PlatformColor(red: 0.20, green: 0.45, blue: 0.80, alpha: 1)
        }
        return SimpleMaterial(color: color, roughness: 1, isMetallic: false)
    }

    /// The entities of one cell, so the scene can hide a detail under a building
    /// and the ground under a road (the road model brings its own ground).
    struct Cell {
        var ground: Entity?
        var detail: Entity?
        /// Water terrain already, so a dock needs no override here.
        var isWater = false
        /// A water tile drawn over this cell's ground while a dock stands on it (R5.4). Made on first use.
        var waterOverride: Entity?
    }

    /// The sunken flat water tile: top at -0.08, below the ground tiles.
    private static func waterMesh(tileSize: Float) -> MeshResource {
        MeshResource.generateBox(width: tileSize, height: 0.12, depth: tileSize)
    }

    private static func waterTile(mesh: MeshResource, material: SimpleMaterial, at center: SIMD3<Float>) -> ModelEntity {
        let tile = ModelEntity(mesh: mesh, materials: [material])
        tile.name = "ground"
        tile.position = center + SIMD3(0, -0.14, 0)
        return tile
    }

    /// One tile per cell of the map. With the Kenney terrain models loaded, each
    /// cell is a sunken ground tile (top at y = 0) plus maybe a detail set, picked
    /// by `TerrainLook`. Without them, a flat colored tile a little smaller than
    /// the cell, so the grid lines show. Water is always a flat sunken color.
    static func build(
        map: TerrainMap, mapper: IsometricGridMapper, material: (Terrain) -> SimpleMaterial,
        factory: BuildingEntityFactory? = nil
    ) -> (root: Entity, cells: [GridPosition: Cell]) {
        let root = Entity()
        root.name = "terrainRoot"
        let tileSize = Float(mapper.tileSize)
        let inset = tileSize * 0.94
        let flat = MeshResource.generateBox(width: inset, height: 0.01, depth: inset)
        let water = waterMesh(tileSize: tileSize)
        let useModels = factory.map { f in TerrainLook.modelNames.allSatisfy { f.hasModelAsset(named: $0) } } ?? false
        var materials: [Terrain: SimpleMaterial] = [:]
        var cells: [GridPosition: Cell] = [:]
        for (cell, terrain) in map.allCells {
            let mat = materials[terrain] ?? material(terrain)
            materials[terrain] = mat
            let center = mapper.worldCenter(of: cell)
            let at = SIMD3(Float(center.x), 0, Float(center.y))
            if terrain == .water {
                let tile = waterTile(mesh: water, material: mat, at: at)
                root.addChild(tile)
                cells[cell] = Cell(ground: tile, detail: nil, isWater: true)
                continue
            }
            guard useModels, let factory else {
                let tile = ModelEntity(mesh: flat, materials: [mat])
                tile.name = "ground"
                tile.position = at + SIMD3(0, 0.005, 0)
                root.addChild(tile)
                cells[cell] = Cell(ground: tile, detail: nil)
                continue
            }
            let look = TerrainLook.pick(terrain, at: cell)
            let turn = simd_quatf(angle: Float(look.turnDegrees) * .pi / 180, axis: [0, 1, 0])
            var entry = Cell()
            for (name, isDetail) in [(look.ground, false), (look.detail, true)] {
                guard let name else { continue }
                let e = factory.entity(forModelName: name)
                e.scale = SIMD3(repeating: tileSize)              // terrain is never shrunk like buildings
                e.position = at
                e.orientation = turn
                e.name = isDetail ? "terrainDetail" : "ground"
                root.addChild(e)
                if isDetail { entry.detail = e } else { entry.ground = e }
            }
            cells[cell] = entry
        }
        return (root, cells)
    }

    /// Hides details under any building or scaffold, and the ground under roads.
    static func update(_ cells: [GridPosition: Cell], covered: Set<GridPosition>, roads: Set<GridPosition>) {
        for (pos, cell) in cells {
            cell.detail?.isEnabled = !covered.contains(pos)
            cell.ground?.isEnabled = !roads.contains(pos)
        }
    }
}

extension TerrainLayer {
    /// Draws water under these cells (the footprint of every placed or being-placed dock, R5.4)
    /// and hides their ground and detail. A cell that is not in the set shows its map look again.
    /// Call it after `update`, which sets the ground and detail of every cell from buildings and roads.
    /// The map data does not change (R5.3).
    static func setWaterOverride(
        _ override: Set<GridPosition>, cells: inout [GridPosition: Cell], root: Entity,
        mapper: IsometricGridMapper, material: (Terrain) -> SimpleMaterial = placeholderMaterial(for:)
    ) {
        let mesh = waterMesh(tileSize: Float(mapper.tileSize))
        let waterMaterial = material(.water)
        for pos in Array(cells.keys) {
            guard var cell = cells[pos], !cell.isWater else { continue }
            if override.contains(pos) {
                if cell.waterOverride == nil {
                    let center = mapper.worldCenter(of: pos)
                    let tile = waterTile(mesh: mesh, material: waterMaterial, at: SIMD3(Float(center.x), 0, Float(center.y)))
                    root.addChild(tile)
                    cell.waterOverride = tile
                    cells[pos] = cell
                }
                cell.waterOverride?.isEnabled = true
                cell.ground?.isEnabled = false
                cell.detail?.isEnabled = false
            } else {
                cell.waterOverride?.isEnabled = false
            }
        }
    }
}

/// The edge of the buildable range (R1.3): four low walls around the Hall grid.
/// SLOT ONLY. A flat placeholder color. A fence model can replace it.
@MainActor
enum EdgeMarker {
    static func build(bounds: GridBounds, mapper: IsometricGridMapper) -> Entity {
        let root = Entity()
        root.name = "edgeMarker"
        let tile = Float(mapper.tileSize)
        let side = Float(bounds.side) * tile
        let thickness: Float = 0.06, height: Float = 0.2
        let material = SimpleMaterial(
            color: PlatformColor(red: 0.45, green: 0.30, blue: 0.15, alpha: 1), roughness: 1, isMetallic: false)
        let low = mapper.worldCenter(of: GridPosition(column: bounds.minColumn, row: bounds.minRow))
        let high = mapper.worldCenter(of: GridPosition(column: bounds.maxColumn, row: bounds.maxRow))
        let minX = Float(low.x) - tile / 2, maxX = Float(high.x) + tile / 2
        let minZ = Float(low.y) - tile / 2, maxZ = Float(high.y) + tile / 2
        let midX = (minX + maxX) / 2, midZ = (minZ + maxZ) / 2
        let walls: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(side, height, thickness), SIMD3(midX, height / 2, minZ)),
            (SIMD3(side, height, thickness), SIMD3(midX, height / 2, maxZ)),
            (SIMD3(thickness, height, side), SIMD3(minX, height / 2, midZ)),
            (SIMD3(thickness, height, side), SIMD3(maxX, height / 2, midZ)),
        ]
        for (size, position) in walls {
            let wall = ModelEntity(mesh: .generateBox(size: size), materials: [material])
            wall.name = "edgeMarker"
            wall.position = position
            root.addChild(wall)
        }
        return root
    }
}

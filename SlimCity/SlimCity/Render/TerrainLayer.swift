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

    /// One flat tile per cell of the map, a little smaller than the cell so the
    /// grid lines show between them.
    static func build(
        map: TerrainMap, mapper: IsometricGridMapper, material: (Terrain) -> SimpleMaterial
    ) -> Entity {
        let root = Entity()
        root.name = "terrainRoot"
        let inset = Float(mapper.tileSize) * 0.94
        let mesh = MeshResource.generateBox(width: inset, height: 0.01, depth: inset)
        var materials: [Terrain: SimpleMaterial] = [:]
        for (cell, terrain) in map.allCells {
            let mat = materials[terrain] ?? material(terrain)
            materials[terrain] = mat
            let center = mapper.worldCenter(of: cell)
            let tile = ModelEntity(mesh: mesh, materials: [mat])
            tile.name = "ground"
            tile.position = SIMD3(Float(center.x), 0.005, Float(center.y))
            root.addChild(tile)
        }
        return root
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

import Foundation
import RealityKit
#if canImport(UIKit)
import UIKit
#endif
import SlimCityCore

/// The shared scaffold (R25.3): a pad, four corner poles and plank rails, sized
/// from the footprint by code. Every building uses it until it has stage parts,
/// so a building works on day one with no art. The tint moves from brown to green
/// as progress grows. Plain boxes only: the look is the owner's to change.
enum SharedScaffold {
    static func make(footprint: Footprint, progress: Double) -> Entity {
        let w = Float(footprint.w) - 0.2
        let d = Float(footprint.h) - 0.2
        let t = Float(min(max(progress, 0), 1))
        let tint = PlatformColor(
            red: CGFloat(0.55 - 0.25 * t), green: CGFloat(0.40 + 0.30 * t), blue: CGFloat(0.25 + 0.05 * t), alpha: 1)
        let wood = SimpleMaterial(color: tint, roughness: 0.9, isMetallic: false)
        let root = Entity()
        root.name = "scaffold"

        func box(_ size: SIMD3<Float>, at p: SIMD3<Float>) {
            let e = ModelEntity(mesh: .generateBox(size: size), materials: [wood])
            e.position = p
            root.addChild(e)
        }

        box([w, 0.05, d], at: [0, 0.025, 0])                               // the pad
        let height: Float = 0.9
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                box([0.06, height, 0.06], at: [sx * w / 2, height / 2, sz * d / 2])   // corner poles
            }
        }
        // Plank rails along the four sides, one more rail as progress grows.
        let rails = 1 + Int(t * 2.99)
        for i in 0..<rails {
            let y = 0.25 + Float(i) * 0.28
            box([w, 0.04, 0.03], at: [0, y, -d / 2])
            box([w, 0.04, 0.03], at: [0, y, d / 2])
            box([0.03, 0.04, d], at: [-w / 2, y, 0])
            box([0.03, 0.04, d], at: [w / 2, y, 0])
        }
        return root
    }
}

import Foundation
import Testing
@testable import SlimCityAppLogic
import SlimCityCore

@Suite("Terrain look")
struct TerrainLookTests {
    private func at(_ c: Int, _ r: Int) -> GridPosition { GridPosition(column: c, row: r) }

    @Test("the hash matches scripts/render_terrain.py, so the preview shows the app's map")
    func hashParity() {
        #expect(TerrainLook.hash(at(0, 0)) == 0)
        #expect(TerrainLook.hash(at(-9, -9)) == 3_025_948_198)
        #expect(TerrainLook.hash(at(5, -3)) == 374_484_477)
        #expect(TerrainLook.hash(at(8, 8)) == 4_042_381_857)
        #expect(TerrainLook.pick(.woods, at: at(-9, -9)) == .init(ground: "ground_plains", detail: "detail_woods_2", turnDegrees: 180))
        #expect(TerrainLook.pick(.plains, at: at(8, 8)) == .init(ground: "ground_plains", detail: nil, turnDegrees: 90))
    }

    @Test("every terrain but water has a ground model; shares fit in 100")
    func models() {
        for t in [Terrain.plains, .woods, .fields, .mountains] {
            #expect(TerrainLook.ground(for: t) != nil)
            #expect((TerrainLook.details[t] ?? []).reduce(0) { $0 + $1.1 } <= 100)
        }
        #expect(TerrainLook.ground(for: .water) == nil)
        #expect(TerrainLook.pick(.water, at: at(3, 3)).detail == nil)
    }

    @Test("woods and mountains use several looks over the map")
    func variety() {
        let cells = (-9...8).flatMap { c in (-9...8).map { at(c, $0) } }
        for t in [Terrain.woods, .mountains, .plains] {
            let looks = Set(cells.map { TerrainLook.pick(t, at: $0).detail ?? "-" })
            #expect(looks.count >= 3, "\(t)")
            let turns = Set(cells.map { TerrainLook.pick(t, at: $0).turnDegrees })
            #expect(turns == [0, 90, 180, 270])
        }
    }
}

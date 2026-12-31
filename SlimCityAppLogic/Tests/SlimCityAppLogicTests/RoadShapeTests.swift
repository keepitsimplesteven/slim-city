import Foundation
import Testing
@testable import SlimCityAppLogic
import SlimCityCore

@Suite("Road shapes")
struct RoadShapeTests {
    private let data: GameData = try! GameData.loadAllPlains()

    private func at(_ c: Int, _ r: Int) -> GridPosition { GridPosition(column: c, row: r) }

    @Test("every neighbor mix has a model, and each open side is one the model shows")
    func allSixteen() {
        // Open sides of each model at turn 0, read from the art by scripts/road_shapes.py.
        let open: [String: Set<Int>] = ["road_end": [2], "road": [0, 2], "road_corner": [1, 2], "road_t": [1, 2, 3],
                                        "road_cross": [0, 1, 2, 3]]
        for mask in 0..<16 {
            let sides = Set((0..<4).filter { mask & (1 << $0) != 0 })          // 0 N, 1 E, 2 S, 3 W
            let p = RoadShape.pick(north: sides.contains(0), east: sides.contains(1),
                                   south: sides.contains(2), west: sides.contains(3))
            #expect(RoadShape.modelNames.contains(p.modelName))
            // A model turned +90 about Y moves its east side to north: side index goes down by one.
            let turned = Set(open[p.modelName]!.map { ($0 - p.turnDegrees / 90 + 4) % 4 })
            if sides.count <= 1 {
                #expect(turned.isSuperset(of: sides), "mask \(mask)")
            } else {
                #expect(turned == sides, "mask \(mask)")
            }
        }
    }

    @Test("a line bends at a corner and splits at a T")
    func network() {
        // ###
        //  #
        let joins: Set = [at(0, 0), at(1, 0), at(2, 0), at(1, 1)]
        #expect(RoadShape.pick(at: at(0, 0), joins: joins) == .init("road_end", 90))
        #expect(RoadShape.pick(at: at(1, 0), joins: joins) == .init("road_t", 0))
        #expect(RoadShape.pick(at: at(1, 1), joins: joins) == .init("road_end", 180))
        let bend: Set = [at(0, 0), at(1, 0), at(1, 1)]
        #expect(RoadShape.pick(at: at(1, 0), joins: bend) == .init("road_corner", 270))
    }

    @Test("roads join other roads and open buildings, not scaffolds")
    func joinTiles() {
        var state = CityState()
        state.buildings = [
            PlacedBuilding(definitionID: "road", anchor: at(5, 5), status: .open),
            PlacedBuilding(definitionID: "house", anchor: at(6, 5), status: .open),
            PlacedBuilding(definitionID: "house", anchor: at(3, 5), status: .scaffold,
                           scaffold: Scaffold(target: .newBuilding, cost: .zero)),
        ]
        let joins = RoadShape.joinTiles(state, catalog: data.catalog)
        #expect(joins.contains(at(5, 5)))
        #expect(joins.contains(at(6, 5)) && joins.contains(at(7, 6)))
        #expect(!joins.contains(at(4, 5)))
        #expect(RoadShape.pick(at: at(5, 5), joins: joins) == .init("road_end", 90))
    }
}

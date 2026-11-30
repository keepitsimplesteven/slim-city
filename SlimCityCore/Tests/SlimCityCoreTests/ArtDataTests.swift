import Foundation
import Testing
@testable import SlimCityCore

@Suite("Art data (R25, task 6.5)")
struct ArtDataTests {
    private let artBuildings = ["hall", "house", "farm", "mill", "quarry"]

    private func bundledJSON() throws -> [String: Any] {
        let url = try #require(Bundle.module.url(forResource: "game-data", withExtension: "json"))
        return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    @Test("Hall, House, Farm, Lumber mill and Quarry have four non-empty stages inside the parts limit")
    func stagesPresent() throws {
        let d = try GameData.load()
        #expect(d.art.partsLimit == 40)
        for id in artBuildings {
            let def = try #require(d.catalog.definition(for: id))
            let limit = d.art.partsLimit
            let okSizes = def.art.stages.allSatisfy { !$0.isEmpty && $0.count <= limit }
            #expect(def.art.stages.count == 4, "\(id)")
            #expect(okSizes, "\(id)")
            #expect(def.art.piecesPerTileSide == 2, "\(id)")
        }
    }

    @Test("the other buildings have no stage parts, so they use the shared scaffold and a box")
    func othersEmpty() throws {
        let d = try GameData.load()
        for def in d.buildings where !artBuildings.contains(def.id) {
            let empty = def.art.stages.allSatisfy { $0.isEmpty }
            #expect(empty, "\(def.id)")
        }
    }

    @Test("a stage that lists more parts than the limit fails the load")
    func overLimit() throws {
        var json = try bundledJSON()
        var art = json["art"] as! [String: Any]
        art["partsLimit"] = 12
        json["art"] = art
        let data = try JSONSerialization.data(withJSONObject: json)
        // The Hall is the first building and its first stage lists 13 parts.
        #expect(throws: GameDataError.tooManyStageParts(building: "hall", stage: 1, count: 13, limit: 12)) {
            try GameData.decode(data)
        }
    }

    @Test("a stage exactly at the limit is fine")
    func atLimit() throws {
        let d = try GameData.load()
        let biggest = d.buildings.flatMap(\.art.stages).map(\.count).max() ?? 0
        var json = try bundledJSON()
        var art = json["art"] as! [String: Any]
        art["partsLimit"] = biggest
        json["art"] = art
        _ = try GameData.decode(JSONSerialization.data(withJSONObject: json))
    }
}

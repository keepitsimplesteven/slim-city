import Foundation
import Testing
@testable import SlimCityCore

@Suite("Data resource")
struct DataResourceTests {
    @Test("game-data.json is bundled with the package")
    func bundled() throws {
        let url = try #require(Bundle.module.url(forResource: "game-data", withExtension: "json"))
        #expect(!(try Data(contentsOf: url)).isEmpty)
    }

    @Test("JSON decimals decode exactly")
    func decimalExact() throws {
        let d = try JSONDecoder().decode([String: Decimal].self, from: Data(#"{"a":1.1,"b":1.584}"#.utf8))
        #expect(d["a"] == Decimal(string: "1.1"))
        #expect(d["b"] == Decimal(string: "1.584"))
    }
}

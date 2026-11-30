import Foundation
import Testing
@testable import SlimCityCore

@Suite("ResourceBundle")
struct ResourceBundleTests {
    @Test("four resources: food, wood, stone, gold")
    func fourResources() {
        #expect(ResourceType.allCases == [.food, .wood, .stone, .gold])
    }

    @Test("fractions stay exact")
    func exactFractions() {
        let a = ResourceBundle(food: Decimal(string: "0.1")!)
        let sum = a + a + a
        #expect(sum[.food] == Decimal(string: "0.3")!)
    }

    @Test("display truncates, never rounds")
    func truncates() {
        let b = ResourceBundle(food: Decimal(string: "60.99")!, wood: Decimal(string: "0.999")!)
        #expect(b.display(.food) == 60)
        #expect(b.display(.wood) == 0)
    }

    @Test("cost compare is exact")
    func exactAfford() {
        let wallet = ResourceBundle(wood: Decimal(string: "23.999")!)
        #expect(!wallet.canAfford(ResourceBundle(wood: 24)))
        #expect(ResourceBundle(wood: 24).canAfford(ResourceBundle(wood: 24)))
    }

    @Test("scaling multiplies every amount")
    func scaling() {
        let b = ResourceBundle(wood: 24, gold: 30).scaled(by: Decimal(string: "1.44")!)
        #expect(b[.wood] == Decimal(string: "34.56")!)
        #expect(b[.gold] == Decimal(string: "43.2")!)
    }

    @Test("subtract clamps at zero; canAfford is the real check")
    func subtractClamps() {
        let b = ResourceBundle(wood: 5) - ResourceBundle(wood: 8)
        #expect(b[.wood] == 0)
        #expect(b.isEmpty)
    }

    @Test("negative input clamps to zero")
    func negativeClamps() {
        #expect(ResourceBundle(gold: -3)[.gold] == 0)
    }

    @Test("codable round trip, missing keys are zero")
    func codable() throws {
        let b = ResourceBundle(food: Decimal(string: "1.5")!, gold: 7)
        let data = try JSONEncoder().encode(b)
        #expect(try JSONDecoder().decode(ResourceBundle.self, from: data) == b)
        let partial = try JSONDecoder().decode(ResourceBundle.self, from: Data(#"{"wood": 30}"#.utf8))
        #expect(partial == ResourceBundle(wood: 30))
    }
}

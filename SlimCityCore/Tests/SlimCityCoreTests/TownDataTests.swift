import Foundation
import Testing
@testable import SlimCityCore

@Suite("Town buildings data (R10.6, R12)")
struct TownDataTests {
    private func bundledJSON() throws -> [String: Any] {
        let url = try #require(Bundle.module.url(forResource: "game-data", withExtension: "json"))
        return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func load(_ edit: (inout [String: Any]) -> Void) throws -> GameData {
        var json = try bundledJSON()
        edit(&json)
        return try GameData.decode(JSONSerialization.data(withJSONObject: json))
    }

    private func expect(_ error: GameDataError, _ edit: (inout [String: Any]) -> Void) {
        #expect(throws: error) { try load(edit) }
    }

    private func editKind(_ id: String, _ json: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
        var missions = json["missions"] as! [String: Any]
        var kinds = missions["kinds"] as! [[String: Any]]
        let i = kinds.firstIndex { $0["id"] as? String == id }!
        edit(&kinds[i])
        missions["kinds"] = kinds
        json["missions"] = missions
    }

    private func editDock(_ json: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
        var dock = json["dock"] as! [String: Any]
        edit(&dock)
        json["dock"] = dock
    }

    @Test("the bundled file has the three blocks and schema version 4")
    func bundled() {
        let d = T.realData
        #expect(d.schemaVersion == 4)
        #expect(d.missions.kinds.map(\.id) == ["patrol", "courier", "repairs", "reflection"])
        #expect(d.missions.tierMultipliers == [1, Decimal(string: "2.5")!, 6])
        #expect(d.marketplace.exchangeRate == 5)
        #expect(d.dock.cities.count == 4)
        #expect(d.dock.terms.map(\.hours) == [24, 48, 72])
        #expect(d.dock.negotiationSlots == 3)
    }

    @Test("a file without the blocks still loads, with empty rules")
    func absent() throws {
        let d = try load { j in
            j["missions"] = nil
            j["marketplace"] = nil
            j["dock"] = nil
        }
        #expect(d.missions == .empty && d.marketplace == .empty && d.dock == .empty)
    }

    @Test("a mission kind needs three increasing targets")
    func targets() {
        expect(.invalidMissionTargets(kind: "patrol")) { j in editKind("patrol", &j) { $0["targets"] = [1000, 2500] } }
        expect(.invalidMissionTargets(kind: "patrol")) { j in editKind("patrol", &j) { $0["targets"] = [1000, 1000, 7500] } }
    }

    @Test("fewer than three mission kinds fails")
    func fewKinds() {
        expect(.tooFewMissionKinds(2)) { j in
            var missions = j["missions"] as! [String: Any]
            missions["kinds"] = Array((missions["kinds"] as! [[String: Any]]).prefix(2))
            j["missions"] = missions
        }
    }

    @Test("a reward resource must exist")
    func rewardResource() {
        expect(.unknownMissionResource(kind: "courier", resource: "mana")) { j in
            editKind("courier", &j) { $0["resource"] = "mana" }
        }
    }

    @Test("a rewardBase at or below 0 fails")
    func rewardBase() {
        expect(.invalidRewardBase(kind: "repairs")) { j in editKind("repairs", &j) { $0["rewardBase"] = 0 } }
    }

    @Test("a city profile needs every tradable resource and no negatives")
    func cityProfile() {
        expect(.invalidCityProfile(city: "greenmere")) { j in
            editDock(&j) { d in
                var cities = d["cities"] as! [[String: Any]]
                var profile = cities[0]["profile"] as! [String: Any]
                profile["stone"] = nil
                cities[0]["profile"] = profile
                d["cities"] = cities
            }
        }
        expect(.invalidCityProfile(city: "ironhaven")) { j in
            editDock(&j) { d in
                var cities = d["cities"] as! [[String: Any]]
                var profile = cities[1]["profile"] as! [String: Any]
                profile["wood"] = -0.1
                cities[1]["profile"] = profile
                d["cities"] = cities
            }
        }
    }

    @Test("terms must be three, increasing in hours and share")
    func terms() {
        expect(.invalidTerms) { j in
            editDock(&j) { d in d["terms"] = Array((d["terms"] as! [[String: Any]]).prefix(2)) }
        }
        expect(.invalidTerms) { j in
            editDock(&j) { d in
                var t = d["terms"] as! [[String: Any]]
                t[2]["hours"] = 48
                d["terms"] = t
            }
        }
        expect(.invalidTerms) { j in
            editDock(&j) { d in
                var t = d["terms"] as! [[String: Any]]
                t[2]["share"] = 0.30
                d["terms"] = t
            }
        }
    }

    @Test("negotiationSlots below 1 fails")
    func slots() {
        expect(.invalidNegotiationSlots(0)) { j in editDock(&j) { $0["negotiationSlots"] = 0 } }
    }

    @Test("exchangeRate at or below 0 fails")
    func rate() {
        expect(.invalidExchangeRate(0)) { j in
            var m = j["marketplace"] as! [String: Any]
            m["exchangeRate"] = 0
            j["marketplace"] = m
        }
    }
}

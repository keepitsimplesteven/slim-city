import Foundation
import Testing
@testable import SlimCityCore

@Suite("GameData file")
struct GameDataTests {
    private func bundledJSON() throws -> [String: Any] {
        let url = try #require(Bundle.module.url(forResource: "game-data", withExtension: "json"))
        return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    /// Loads a copy of the bundled file after `edit` changes it.
    private func load(_ edit: (inout [String: Any]) -> Void) throws -> GameData {
        var json = try bundledJSON()
        edit(&json)
        return try GameData.decode(JSONSerialization.data(withJSONObject: json))
    }

    private func editBuilding(_ id: String, _ json: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
        var list = json["buildings"] as! [[String: Any]]
        let i = list.firstIndex { $0["id"] as? String == id }!
        edit(&list[i])
        json["buildings"] = list
    }

    private func expect(_ error: GameDataError, _ edit: (inout [String: Any]) -> Void) throws {
        #expect(throws: error) { try load(edit) }
    }

    // MARK: stockpile construction rules

    private func editConstruction(_ json: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
        var c = json["construction"] as! [String: Any]
        edit(&c)
        json["construction"] = c
    }

    @Test("maxOpenScaffolds below 1 fails")
    func badMaxOpen() throws {
        try expect(.invalidMaxOpenScaffolds(0)) { j in editConstruction(&j) { $0["maxOpenScaffolds"] = 0 } }
    }

    @Test("a negative scaffoldBaseWeight fails")
    func badBaseWeight() throws {
        try expect(.invalidScaffoldBaseWeight(-1)) { j in editConstruction(&j) { $0["scaffoldBaseWeight"] = -1 } }
    }

    @Test("a missing or zero pullPerDay entry fails")
    func badPull() throws {
        try expect(.invalidPullPerDay(resource: "wood")) { j in
            editConstruction(&j) { c in
                var p = c["pullPerDay"] as! [String: Any]
                p["wood"] = 0
                c["pullPerDay"] = p
            }
        }
        try expect(.invalidPullPerDay(resource: "gold")) { j in
            editConstruction(&j) { c in
                var p = c["pullPerDay"] as! [String: Any]
                p.removeValue(forKey: "gold")
                c["pullPerDay"] = p
            }
        }
    }

    @Test("a reserve entry that is not a resource fails")
    func badReserve() throws {
        try expect(.unknownReserveResource("water")) { j in
            editConstruction(&j) { $0["reserveResources"] = ["food", "water"] }
        }
    }

    @Test("precision outside 0 to 6 fails")
    func badPrecision() throws {
        try expect(.invalidPrecision(7)) { j in editConstruction(&j) { $0["precision"] = 7 } }
        try expect(.invalidPrecision(-1)) { j in editConstruction(&j) { $0["precision"] = -1 } }
    }

    @Test("buildingScale outside 0.5 to 1.0 fails")
    func badScale() throws {
        for value in [0.4, 1.1] {
            #expect(throws: GameDataError.self) {
                try load { j in
                    var art = j["art"] as! [String: Any]
                    art["buildingScale"] = value
                    j["art"] = art
                }
            }
        }
    }

    @Test("the removed assemble field and alternativeFillRules hook are gone")
    func removed() throws {
        let j = try bundledJSON()
        #expect((j["construction"] as! [String: Any])["assemble"] == nil)
        #expect((j["hooks"] as! [String: Any])["alternativeFillRules"] == nil)
    }

    // MARK: the bundled file

    @Test("the bundled file loads and passes every check")
    func bundledLoads() throws {
        let data = try GameData.load()
        #expect(data.schemaVersion == 4)
        #expect(data.hallMaxLevel == 5)
    }

    @Test("ten buildings, with the sim ids and records, then the road")
    func tenBuildings() throws {
        let ids = try GameData.load().buildings.map(\.id)
        #expect(ids == ["hall", "house", "farm", "mill", "quarry", "carpenter", "board", "dock", "market", "bank", "records", "road"])
    }

    @Test("sim numbers carried over")
    func simNumbers() throws {
        let d = try GameData.load()
        #expect(d.earning.cap == Decimal(string: "1.5"))
        #expect(d.construction.workerCurve == [0, 1, Decimal(string: "1.5")!, Decimal(string: "1.8")!])
        #expect(d.construction.maxWorkersPerScaffold == 3)
        #expect(d.construction.maxOpenScaffolds == 3)
        #expect(d.construction.scaffoldBaseWeight == 0)
        #expect(d.construction.reserveResources == ["food"])
        #expect(d.construction.precision == 3)
        #expect(d.construction.pullPerDay == ["food": 2400, "wood": 720, "stone": 288, "gold": 2400])
        #expect(d.art.buildingScale == Decimal(string: "0.9")!)
        #expect(d.people.foodIntervalMinutes == 60)
        #expect(d.people.foodPerPersonDay == 12)
        #expect(d.logRetentionDays == 7)
        #expect(d.costGrowth == Decimal(string: "1.2")!)
        #expect(d.grid.start == 10)
        #expect(d.rule(for: .food)?.base == 100)
        #expect(d.rule(for: .gold)?.goal == .fixed(10_000))
        let farm = try #require(d.catalog.definition(for: "farm"))
        #expect(farm.baseCost == ResourceBundle(wood: 24, gold: 30))
        #expect(farm.unlockLevel == 1)
        #expect(farm.workerCapacity == 3)
        let hall2 = try #require(d.catalog.definition(for: "hall")?.upgrade("hall.2"))
        #expect(hall2.cost == ResourceBundle(food: 300, wood: 90, stone: 36, gold: 300))
        #expect(hall2.requiredBuildings == ["house", "farm"])
    }

    @Test("starter unlock levels")
    func unlockLevels() throws {
        let c = try GameData.load().catalog
        let levels = Dictionary(uniqueKeysWithValues: c.definitions.map { ($0.id, $0.unlockLevel) })
        #expect(levels == ["hall": 1, "house": 1, "farm": 1, "mill": 2, "quarry": 2, "carpenter": 2,
                           "board": 3, "dock": 3, "market": 4, "bank": 4, "records": 5, "road": 2])
    }

    @Test("Bank, Workshop and Records are 2x2 placeholders")
    func placeholderFootprints() throws {
        let c = try GameData.load().catalog
        for id in ["bank", "carpenter", "records", "house", "board"] {
            #expect(c.definition(for: id)?.footprint == Footprint(w: 2, h: 2))
        }
        #expect(c.definition(for: "hall")?.footprint == Footprint(w: 3, h: 3))
        #expect(c.definition(for: "mill")?.footprint == Footprint(w: 2, h: 3))
        #expect(c.definition(for: "quarry")?.footprint == Footprint(w: 4, h: 2))
    }

    @Test("hooks are all present and all off, each with a note")
    func hooksOff() throws {
        let hooks = try GameData.load().hooks
        #expect(Set(hooks.keys) == GameData.requiredHooks)
        for (name, hook) in hooks {
            #expect(!hook.on, "\(name) must default to off")
            #expect(!hook.note.isEmpty)
        }
    }

    @Test("five hints, five badges, both Hall starts with done as the default")
    func rows() throws {
        let d = try GameData.load()
        #expect(d.hints.count == 5)
        #expect(d.badges.map(\.id) == ["ready", "needsWorkers", "needsFood", "starved", "connected"])
        #expect(Set(d.onboarding.hallStarts.keys) == ["done", "scaffold"])
        let placeHall = try #require(d.onboarding.steps.first { $0.kind == "placeHall" })
        #expect(placeHall.hallStart == "done")
        #expect(d.onboarding.hallStarts["scaffold"]?.autoAssignWorkers == 1)
    }

    @Test("BuildingCatalog.default comes from the data file")
    func defaultCatalog() throws {
        #expect(BuildingCatalog.default == (try GameData.load().catalog))
        #expect(BuildingCatalog.default.definition(for: "farm")?.displayName == "Farm")
    }

    @Test("a data copy round-trips through encode and decode")
    func roundTrip() throws {
        let d = try GameData.load()
        let back = try GameData.decode(JSONEncoder().encode(d))
        #expect(back == d)
    }

    // MARK: one bad copy per rule

    @Test("not JSON at all")
    func malformed() {
        #expect(throws: (any Error).self) { try GameData.decode(Data("nope".utf8)) }
    }

    @Test("unknown resource id in a cost")
    func unknownResourceInCost() throws {
        try expect(.unknownResource("iron")) { j in
            editBuilding("farm", &j) { $0["baseCost"] = ["iron": 3] }
        }
    }

    @Test("unknown resource id in the resources section")
    func unknownResourceKey() throws {
        try expect(.unknownResource("iron")) { j in
            var r = j["resources"] as! [String: Any]
            r["iron"] = r["food"]
            j["resources"] = r
        }
    }

    @Test("missing resource row")
    func missingResource() throws {
        try expect(.missingResource("stone")) { j in
            var r = j["resources"] as! [String: Any]
            r["stone"] = nil
            j["resources"] = r
        }
    }

    @Test("unknown building id in a required list")
    func unknownBuilding() throws {
        try expect(.unknownBuilding("castle")) { j in
            editBuilding("hall", &j) { b in
                var ups = b["upgrades"] as! [[String: Any]]
                ups[0]["requiredBuildings"] = ["castle"]
                b["upgrades"] = ups
            }
        }
    }

    @Test("duplicate building id")
    func duplicateBuilding() throws {
        try expect(.duplicateBuilding("farm")) { j in
            var list = j["buildings"] as! [[String: Any]]
            list.append(list.first { $0["id"] as? String == "farm" }!)
            j["buildings"] = list
        }
    }

    @Test("unknown upgrade id in needs")
    func unknownUpgrade() throws {
        try expect(.unknownUpgrade(building: "farm", id: "farm.9")) { j in
            editBuilding("farm", &j) { b in
                var ups = b["upgrades"] as! [[String: Any]]
                ups[0]["needs"] = ["farm.9"]
                b["upgrades"] = ups
            }
        }
    }

    @Test("unknown effect target")
    func unknownTarget() throws {
        try expect(.unknownEffectTarget(building: "house", target: "iron")) { j in
            editBuilding("house", &j) { b in
                var fx = b["effects"] as! [[String: Any]]
                fx[0]["target"] = "iron"
                b["effects"] = fx
            }
        }
    }

    @Test("replaces names an effect that does not exist")
    func unknownEffect() throws {
        try expect(.unknownEffect(building: "farm", id: "ghost")) { j in
            editBuilding("farm", &j) { b in
                var ups = b["upgrades"] as! [[String: Any]]
                var fx = ups[0]["effects"] as! [[String: Any]]
                fx[0]["replaces"] = "ghost"
                ups[0]["effects"] = fx
                b["upgrades"] = ups
            }
        }
    }

    @Test("stage lists a part the building does not declare")
    func unknownStagePart() throws {
        try expect(.unknownStagePart(building: "farm", part: "barn")) { j in
            editBuilding("farm", &j) { b in
                var art = b["art"] as! [String: Any]
                art["stages"] = [["barn"], [], [], []]
                b["art"] = art
            }
        }
    }

    @Test("declared parts make a stage valid")
    func declaredStagePart() throws {
        _ = try load { j in
            editBuilding("farm", &j) { b in
                var art = b["art"] as! [String: Any]
                art["parts"] = ["barn"]
                art["stages"] = [["barn"], [], [], []]
                b["art"] = art
            }
        }
    }

    @Test("a building needs exactly four stages")
    func stageCount() throws {
        try expect(.wrongStageCount(building: "farm", count: 2)) { j in
            editBuilding("farm", &j) { b in
                var art = b["art"] as! [String: Any]
                art["stages"] = [[], []]
                b["art"] = art
            }
        }
    }

    @Test("zero-size footprint")
    func footprint() throws {
        try expect(.invalidFootprint(building: "house")) { j in
            editBuilding("house", &j) { $0["footprint"] = ["w": 0, "h": 2] }
        }
    }

    @Test("unknown badge id")
    func unknownBadge() throws {
        try expect(.unknownBadge("shiny")) { j in
            var badges = j["badges"] as! [[String: Any]]
            badges[0]["id"] = "shiny"
            j["badges"] = badges
        }
    }

    @Test("unknown hint trigger")
    func unknownTrigger() throws {
        try expect(.unknownHintTrigger(hint: "start", trigger: "never")) { j in
            var hints = j["hints"] as! [[String: Any]]
            hints[0]["trigger"] = "never"
            j["hints"] = hints
        }
    }

    @Test("unknown Hall start")
    func unknownHallStart() throws {
        try expect(.unknownHallStart("moon")) { j in
            var ob = j["onboarding"] as! [String: Any]
            var steps = ob["steps"] as! [[String: Any]]
            let i = steps.firstIndex { $0["kind"] as? String == "placeHall" }!
            steps[i]["hallStart"] = "moon"
            ob["steps"] = steps
            j["onboarding"] = ob
        }
    }

    @Test("unlock level outside the Hall levels")
    func unlockOutOfRange() throws {
        try expect(.unlockLevelOutOfRange(building: "farm", level: 6)) { j in
            editBuilding("farm", &j) { $0["unlockLevel"] = 6 }
        }
    }

    @Test("the Hall is required")
    func missingHall() throws {
        try expect(.missingHall) { j in
            j["buildings"] = (j["buildings"] as! [[String: Any]]).filter { $0["id"] as? String != "hall" }
        }
    }

    @Test("every Hall level has a node, in order")
    func hallNode() throws {
        try expect(.hallLevelMissingNode(level: 3)) { j in
            editBuilding("hall", &j) { b in
                var ups = b["upgrades"] as! [[String: Any]]
                ups.remove(at: 1)
                b["upgrades"] = ups
            }
        }
    }

    @Test("every hook must be listed")
    func missingHook() throws {
        try expect(.missingHook("foodPenalty")) { j in
            var hooks = j["hooks"] as! [String: Any]
            hooks["foodPenalty"] = nil
            j["hooks"] = hooks
        }
    }
}

@Suite("Feedback 1 data")
struct Feedback1DataTests {
    @Test("every resource has a name and icon; every upgrade has a display name")
    func names() {
        let d = T.data
        for (id, rule) in d.resources { #expect(!rule.displayName.isEmpty && !rule.icon.isEmpty, "\(id)") }
        for b in d.buildings { for u in b.upgrades { #expect(u.displayName != nil, "\(u.id)") } }
        #expect(d.buildings.first { $0.id == "hall" }?.upgrades.first?.title == "Village Hall Lv 2")
    }
}

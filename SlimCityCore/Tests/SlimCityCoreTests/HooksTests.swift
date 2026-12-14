import Foundation
import Testing
@testable import SlimCityCore

/// Task 7.2 (R30): every switched-off hook is in the data file as false, has a
/// one-line note, and has a test that proves the off behavior. This suite holds
/// the list and the two hooks that no other suite covers. Where the others are:
///
/// | Hook | Off behavior proven in |
/// |---|---|
/// | `foodPenalty` | `FoodServiceTests.penaltyOff` (and `penaltyOn`: flags, applies nothing) |
/// | `neighborBonuses` | `EffectsEngineTests.neighborsIgnored` and below |
/// | `typedInFilter` | `EarningEngineTests.hooksOff`, `typedIn` |
/// | `ringOverflow` | `EarningEngineTests.hooksOff`, `overflow` |
/// | `alternativeFillRules` | below |
/// | `minimalPayoutForm` | `CityViewModel` collected-modal tests in SlimCityAppLogic (`defaultModal`, `minimal`) |
@Suite("Switched-off hooks (R30)")
struct HooksTests {
    private let data = T.data

    @Test("the six hooks of R30.2 are all listed, all false, each with a one-line note")
    func listed() {
        #expect(Set(data.hooks.keys) == [
            "foodPenalty", "neighborBonuses", "typedInFilter", "ringOverflow",
            "alternativeFillRules", "minimalPayoutForm",
        ])
        for (name, hook) in data.hooks {
            #expect(!hook.on, "\(name) must be off")
            #expect(!hook.note.isEmpty && !hook.note.contains("\n"), "\(name) needs a one-line note")
        }
    }

    @Test("the payout form defaults to the modal")
    func payoutDefault() {
        #expect(data.hud.payoutForm == "modal")
    }

    private func withHook(_ name: String) -> GameData {
        var hooks = data.hooks
        hooks[name] = Hook(on: true, note: "test")
        return GameData(replacingHooks: hooks, of: data)
    }

    private func fill(_ data: GameData) -> ResourceBundle {
        let farm = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 1000), workers: 2))
        let state = CityState(buildings: [farm])
        let day = DayKey(year: 2026, month: 3, day: 15)
        let reading = SourceReading(source: .exercise, day: day, total: 15, goal: 30)
        let r = EarningEngine.apply(
            SyncInput(readings: [reading], now: Date(timeIntervalSince1970: 1_000_000)),
            state: state, paid: PaidProgress(), log: StateLog(baseline: state), data: data)
        return r.barFills[farm.id] ?? .zero
    }

    @Test("alternative fill rules: the ring fill is the only rule, whatever the hook says")
    func alternativeFill() {
        let off = fill(data)
        #expect(off == ResourceBundle(wood: 45))                  // 30 x 0.5 x 2.0 x curve(2) 1.5
        #expect(fill(withHook("alternativeFillRules")) == off)    // not built in the MVP
    }

    @Test("neighbor bonuses: nothing evaluates the reserved scope, on or off")
    func neighbors() {
        let def = BuildingDefinition(
            id: "x", displayName: "X", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            effects: [Effect(kind: .add, target: "gold", amount: 5, scope: .neighbors)])
        let city = CityState(buildings: [T.building("x"), T.building("x")])
        let catalog = BuildingCatalog(definitions: [def])
        #expect(EffectsEngine.total(.gold, in: city, catalog: catalog) == 0)
    }

    @Test("turning on a hook that has no code changes no game number")
    func unbuiltHooksChangeNothing() {
        let on = withHook("neighborBonuses")
        let farm = T.building("farm", stationed: 1)
        let city = CityState(buildings: [farm])
        let before = EffectsEngine.total(.food, in: city, catalog: data.catalog)
        let after = EffectsEngine.total(.food, in: city, catalog: on.catalog)
        #expect(before == after)
    }
}

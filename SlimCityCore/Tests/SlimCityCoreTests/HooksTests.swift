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
/// /// | `minimalPayoutForm` | `CityViewModel` collected-modal tests in SlimCityAppLogic (`defaultModal`, `minimal`) |
@Suite("Switched-off hooks (R30)")
struct HooksTests {
    private let data = T.data

    @Test("the hooks of R30.2 and the boosters stub are all listed, all false, each with a one-line note")
    func listed() {
        #expect(Set(data.hooks.keys) == [
            "foodPenalty", "neighborBonuses", "typedInFilter", "ringOverflow",
            "minimalPayoutForm", "boosters",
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

    @Test("neighbor bonuses: nothing evaluates the reserved scope, on or off")
    func neighbors() {
        let def = BuildingDefinition(
            id: "x", displayName: "X", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            effects: [Effect(kind: .add, target: "gold", amount: 5, scope: .neighbors)])
        let city = CityState(buildings: [T.building("x"), T.building("x")])
        let catalog = BuildingCatalog(definitions: [def])
        #expect(EffectsEngine.total(.gold, in: city, catalog: catalog, layout: .empty) == 0)
    }

    @Test("turning on a hook that has no code changes no game number")
    func unbuiltHooksChangeNothing() {
        let on = withHook("neighborBonuses")
        let farm = T.building("farm", stationed: 1)
        let city = CityState(buildings: [farm])
        let before = EffectsEngine.total(.food, in: city, catalog: data.catalog, layout: .empty)
        let after = EffectsEngine.total(.food, in: city, catalog: on.catalog, layout: .empty)
        #expect(before == after)
    }
}

import Foundation
import Testing
@testable import SlimCityCore

#if DEBUG
/// Debug income: priced like real progress, but no cap and no paid progress.
@Suite("Debug income events")
struct DebugIncomeTests {
    private let t0 = Date(timeIntervalSince1970: 5_000_000)
    private let day = DayKey(year: 2026, month: 3, day: 15)

    @Test("one full ring pays the rule's base, and past the daily cap it keeps paying")
    func ignoresCap() {
        let one = EarningEngine.debugEvents(fraction: 1, at: t0, day: day, log: StateLog(), data: T.data)
        let five = EarningEngine.debugEvents(fraction: 5, at: t0, day: day, log: StateLog(), data: T.data)   // cap is 1.5
        #expect(!one.isEmpty)
        for e in one {
            let big = five.first { $0.resource == e.resource }
            #expect(big?.amount == e.amount * 5)
        }
    }

    @Test("debug events flow through the replay into the stockpile")
    func advancesScaffold() throws {
        let events = EarningEngine.debugEvents(fraction: 1, at: t0, day: day, log: StateLog(), data: T.data)
        let wood = try #require(events.first { $0.resource == .wood })
        let scaffold = PlacedBuilding(
            definitionID: "house", anchor: GridPosition(column: 2, row: 2), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: wood.amount * 2), workers: 1))
        let state = CityState(wallet: .zero, buildings: [scaffold])
        let r = ConstructionReplay.run(
            state, events: events, food: FoodState(lastFoodAt: t0), from: t0, to: t0, data: T.data)
        #expect(r.state.wallet[.wood] == wood.amount)
        #expect(r.state.buildings[0].scaffold?.gathered[.wood] == 0)
    }

    @Test("a non-positive fraction pays nothing")
    func zero() {
        #expect(EarningEngine.debugEvents(fraction: 0, at: t0, day: day, log: StateLog(), data: T.data).isEmpty)
    }
}
#endif

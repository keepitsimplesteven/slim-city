import Foundation
import Testing
@testable import SlimCityCore

@Suite("FoodService")
struct FoodServiceTests {
    private let data = T.data
    private let t0 = Date(timeIntervalSince1970: 2_000_000)
    private func hours(_ h: Double) -> Date { t0.addingTimeInterval(h * 3600) }

    /// An open Hall: 2 people, all free. Rate 12/day each: 1 food per 60 minutes.
    private func city(food: Decimal, _ extra: PlacedBuilding...) -> CityState {
        CityState(wallet: ResourceBundle(food: food), buildings: [T.building("hall")] + extra)
    }

    @Test("a 60 minute interval takes people x rate x 60/1440")
    func intervalNeed() {
        #expect(FoodService.intervalNeed(city(food: 0), data: data) == 1)
        let big = city(food: 0, T.building("house"), T.building("house"))   // 2 + 2 + 2 people
        #expect(FoodService.intervalNeed(big, data: data) == 3)
    }

    @Test("each whole interval is eaten; a partial interval waits")
    func wholeIntervals() {
        let r = FoodService.consume(to: hours(3.5), state: city(food: 10), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.state.wallet[.food] == 7)
        #expect(r.report.eaten == 3)
        #expect(r.report.intervals == 3)
        #expect(!r.report.shortage)
        #expect(r.food.lastFoodAt == hours(3))
    }

    @Test("nothing is eaten before the first interval ends")
    func tooSoon() {
        let r = FoodService.consume(to: hours(0.9), state: city(food: 10), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.report.intervals == 0)
        #expect(r.state.wallet[.food] == 10)
        #expect(r.food.lastFoodAt == t0)
    }

    @Test("food never goes below 0; a shortage starts one grace day")
    func shortage() {
        let r = FoodService.consume(to: hours(5), state: city(food: 2), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.state.wallet[.food] == 0)
        #expect(r.report.eaten == 2)
        #expect(r.report.shortage)
        #expect(r.report.graceStarted)
        #expect(r.food.graceStartedAt == hours(3))    // the third interval was the first unpaid one
    }

    @Test("a later full interval ends the grace day")
    func graceEnds() {
        let start = FoodState(lastFoodAt: t0, graceStartedAt: t0)
        let r = FoodService.consume(to: hours(1), state: city(food: 5), food: start, data: data)
        #expect(r.food.graceStartedAt == nil)
        #expect(!r.report.shortage)
    }

    @Test("a gap replays each missed interval in order")
    func gapReplay() {
        // Food 3 over a 6 hour gap: intervals 1-3 paid, 4-6 short. The grace day starts at hour 4.
        let r = FoodService.consume(to: hours(6), state: city(food: 3), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.report.intervals == 6)
        #expect(r.report.eaten == 3)
        #expect(r.food.graceStartedAt == hours(4))
        #expect(r.food.lastFoodAt == hours(6))
    }

    @Test("a gap is replayed only inside the 7 day window")
    func window() {
        let r = FoodService.consume(to: hours(24 * 10), state: city(food: 100_000), food: FoodState(lastFoodAt: t0), data: data)
        #expect(r.report.intervals == 7 * 24)
        #expect(r.state.wallet[.food] == Decimal(99_832))
        #expect(r.food.lastFoodAt == hours(24 * 10))
    }

    @Test("the penalty hook is off: after the grace day nothing is due")
    func penaltyOff() {
        let start = FoodState(lastFoodAt: t0, graceStartedAt: t0)
        let r = FoodService.consume(to: hours(48), state: city(food: 0), food: start, data: data)
        #expect(r.report.shortage)
        #expect(!r.report.penaltyDue)
        #expect(r.state.wallet[.food] == 0)
    }

    @Test("the penalty hook on: it is flagged after the grace day, and still applies nothing")
    func penaltyOn() {
        var hooks = data.hooks
        hooks["foodPenalty"] = Hook(on: true, note: "test")
        let on = GameData(replacingHooks: hooks, of: data)
        let start = FoodState(lastFoodAt: t0, graceStartedAt: t0)
        let early = FoodService.consume(to: hours(10), state: city(food: 0), food: start, data: on)
        #expect(!early.report.penaltyDue)
        let late = FoodService.consume(to: hours(48), state: city(food: 0), food: start, data: on)
        #expect(late.report.penaltyDue)
        #expect(late.state.wallet == .zero)
    }

    @Test("free people eat at their own rate")
    func freeRate() {
        let free = PeopleRules(
            foodPerPersonDay: 12, freeFoodPerPersonDay: 24, foodIntervalMinutes: 60, graceDays: 1)
        let custom = GameData(replacingPeople: free, of: data)
        // 2 people, all free: 2 x 24 / 24 = 2 per hour.
        #expect(FoodService.intervalNeed(city(food: 0), data: custom) == 2)
        // Station one of them on a farm: 1 working (12) + 1 free (24) = 36/day.
        let working = city(food: 0, T.building("farm", stationed: 1))
        #expect(FoodService.intervalNeed(working, data: custom) == Decimal(string: "1.5")!)
    }

    @Test("a foodDrain multiplier slows the drain")
    func drain() {
        let slow = BuildingDefinition(
            id: "pantry", displayName: "Pantry", footprint: Footprint(w: 1, h: 1), baseCost: .zero,
            effects: [Effect(kind: .multiply, target: "foodDrain", amount: Decimal(string: "0.5")!)])
        let custom = GameData(replacingBuildings: data.buildings + [slow], of: data)
        let s = city(food: 0, T.building("pantry"))
        #expect(FoodService.intervalNeed(s, data: custom) == Decimal(string: "0.5")!)
    }

    @Test("food state is codable")
    func codable() throws {
        let f = FoodState(lastFoodAt: t0, graceStartedAt: hours(2))
        #expect(try JSONDecoder().decode(FoodState.self, from: JSONEncoder().encode(f)) == f)
    }
}

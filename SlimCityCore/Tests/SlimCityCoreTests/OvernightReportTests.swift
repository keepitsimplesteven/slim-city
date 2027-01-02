import Foundation
import Testing
@testable import SlimCityCore

@Suite("OvernightReport (R10)")
struct OvernightReportTests {
    private let t0 = Date(timeIntervalSince1970: 4_000_000)
    private func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
    private let d1 = DayKey(year: 1970, month: 2, day: 16)
    private let d2 = DayKey(year: 1970, month: 2, day: 17)

    private func data() -> GameData {
        let c = T.data.construction
        let rules = ConstructionRules(
            workerCurve: c.workerCurve, maxWorkersPerScaffold: c.maxWorkersPerScaffold,
            maxOpenScaffolds: c.maxOpenScaffolds, scaffoldBaseWeight: c.scaffoldBaseWeight,
            pullPerDay: ["food": 240, "wood": 240, "stone": 240, "gold": 240],
            reserveResources: c.reserveResources, precision: c.precision)
        return GameData(replacingConstruction: rules, of: T.data)
    }
    private func scaffold(_ wood: Decimal, workers: Int) -> PlacedBuilding {
        T.building("farm", status: .scaffold, scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: wood), workers: workers))
    }
    private func run(_ s: CityState, _ events: [EarnEvent], hours: Double) -> ReplayResult {
        ConstructionReplay.run(s, events: events, food: FoodState(lastFoodAt: t0), from: t0, to: h(hours), data: data())
    }

    private func entry(_ received: Int) -> ContractLogEntry {
        ContractLogEntry(
            city: "ironhaven", cityName: "Ironhaven", termHours: 24, sentResource: .wood, sentAmount: 25,
            receivedResource: .stone, receivedAmount: received, endedAt: h(5))
    }

    @Test("a settled contract alone makes a report, with its lines")
    func contractOnly() throws {
        let replay = run(CityState(wallet: ResourceBundle(), buildings: []), [], hours: 6)
        #expect(OvernightReport.make(events: [], replay: replay) == nil)
        let r = try #require(OvernightReport.make(events: [], replay: replay, contracts: [entry(7)]))
        #expect(r.contracts.map(\.sentLine) == ["You sent 25 wood to Ironhaven"])
        #expect(r.contracts.map(\.receivedLine) == ["You received 7 stone from Ironhaven"])
    }

    @Test("contracts ride along with a night's earnings")
    func contractWithEarnings() throws {
        let events = [EarnEvent(time: h(1), resource: .wood, amount: 20, day: d1)]
        let replay = run(CityState(wallet: ResourceBundle(), buildings: []), events, hours: 6)
        let r = try #require(OvernightReport.make(events: events, replay: replay, contracts: [entry(7), entry(9)]))
        #expect(r.contracts.count == 2)
        #expect(r.dayPayouts.count == 1)
    }

    @Test("a night with earnings and pulls lists each scaffold's gains and when it became ready")
    func night() throws {
        let a = scaffold(30, workers: 1), b = scaffold(500, workers: 1)
        let start = CityState(wallet: ResourceBundle(wood: 100), buildings: [a, b])
        let events = [
            EarnEvent(time: h(1), resource: .wood, amount: 20, day: d1),
            EarnEvent(time: h(9), resource: .stone, amount: 5, day: d2),
        ]
        let replay = run(start, events, hours: 30)
        let report = OvernightReport.make(events: events, replay: replay)
        let r = try #require(report)
        #expect(r.scaffolds.count == 2)
        let lineA = try #require(r.scaffolds.first { $0.id == a.id })
        #expect(lineA.readyAt != nil)                 // a fills during the gap
        #expect(lineA.earned[.wood] + lineA.pulled[.wood] == 30)
        let lineB = try #require(r.scaffolds.first { $0.id == b.id })
        #expect(lineB.readyAt == nil)
        #expect(lineB.pulled[.wood] > 0)
        #expect(r.toStockpile[.stone] == 5)           // nothing needs stone
        #expect(r.dayPayouts.map(\.day) == [d1, d2])
        #expect(r.dayPayouts[0].amount == ResourceBundle(wood: 20))
        #expect(r.dayPayouts[1].amount == ResourceBundle(stone: 5))
    }

    @Test("nothing happened gives no report")
    func nothing() {
        let a = scaffold(30, workers: 1)
        let replay = run(CityState(buildings: [a]), [], hours: 30)      // empty stock, no events
        #expect(OvernightReport.make(events: [], replay: replay) == nil)
    }

    @Test("a 3 day gap reports every scaffold's gains")
    func threeDays() {
        let a = scaffold(1000, workers: 2), b = scaffold(1000, workers: 1)
        let start = CityState(wallet: ResourceBundle(wood: 5000), buildings: [a, b])
        let replay = run(start, [], hours: 72)
        let r = OvernightReport.make(events: [], replay: replay)
        #expect(r?.scaffolds.count == 2)
        #expect(r?.scaffolds.allSatisfy { $0.pulled[.wood] > 0 && $0.earned.isEmpty } == true)
    }

    @Test("only earnings to the stockpile still make a report")
    func stockOnly() {
        let events = [EarnEvent(time: h(2), resource: .gold, amount: 7, day: d1)]
        let replay = run(CityState(), events, hours: 5)
        let r = OvernightReport.make(events: events, replay: replay)
        #expect(r?.scaffolds.isEmpty == true)
        #expect(r?.toStockpile == ResourceBundle(gold: 7))
    }
}

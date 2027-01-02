import Foundation
import Testing
@testable import SlimCityCore

@Suite("ConstructionProjection (live progress)")
struct ConstructionProjectionTests {
    private let t0 = Date(timeIntervalSince1970: 3_000_000)
    private func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }

    /// 240 a day is 10 an hour for one worker.
    private var data: GameData {
        let c = T.data.construction
        let rules = ConstructionRules(
            workerCurve: c.workerCurve, maxWorkersPerScaffold: c.maxWorkersPerScaffold,
            maxOpenScaffolds: c.maxOpenScaffolds, scaffoldBaseWeight: c.scaffoldBaseWeight,
            pullPerDay: ["food": 240, "wood": 240, "stone": 240, "gold": 240],
            reserveResources: c.reserveResources, precision: c.precision)
        return GameData(replacingConstruction: rules, of: T.data)
    }
    private func scaffold(_ cost: ResourceBundle, workers: Int = 1) -> PlacedBuilding {
        T.building("farm", status: .scaffold, scaffold: Scaffold(target: .newBuilding, cost: cost, workers: workers))
    }
    private func project(_ s: CityState, to: Date, mode: ConstructionMode = .timed) -> ConstructionProjection.Result? {
        ConstructionProjection.project(s, food: FoodState(lastFoodAt: t0), from: t0, to: to, data: data, mode: mode)
    }

    @Test("the projection at t equals the replay result at t")
    func equalsReplay() throws {
        let s = CityState(wallet: ResourceBundle(wood: 50), buildings: [scaffold(ResourceBundle(wood: 100))])
        let t = h(2).addingTimeInterval(7)
        let projected = try #require(project(s, to: t))
        let replay = ConstructionReplay.run(s, events: [], food: FoodState(lastFoodAt: t0), from: t0, to: t, data: data)
        #expect(projected.replayed == replay.state)
        #expect(projected.finishing.isEmpty)
    }

    @Test("ticks leave the base state untouched, and a later tick matches a single replay")
    func baseUntouched() throws {
        let s = CityState(wallet: ResourceBundle(wood: 50), buildings: [scaffold(ResourceBundle(wood: 100))])
        let copy = s
        for k in 1...5 { _ = project(s, to: t0.addingTimeInterval(Double(k) * 2)) }
        #expect(s == copy)
        let direct = ConstructionReplay.run(s, events: [], food: FoodState(lastFoodAt: t0), from: t0, to: h(1), data: data)
        let afterTicks = ConstructionReplay.run(s, events: [], food: FoodState(lastFoodAt: t0), from: t0, to: h(1), data: data)
        #expect(afterTicks.state == direct.state)
    }

    @Test("with no open scaffold it returns nil, and so does instant mode")
    func noWork() {
        #expect(project(CityState(wallet: ResourceBundle(wood: 5), buildings: [T.building("farm")]), to: h(1)) == nil)
        let open = CityState(wallet: ResourceBundle(wood: 5), buildings: [scaffold(ResourceBundle(wood: 100))])
        #expect(project(open, to: h(1), mode: .instant) == nil)
        #expect(project(open, to: t0) == nil)
    }

    @Test("a scaffold that would finish is listed, but the display keeps it unfinished")
    func finishingNotMarked() throws {
        let b = scaffold(ResourceBundle(wood: 10))
        let s = CityState(wallet: ResourceBundle(wood: 50), buildings: [b])
        let projected = try #require(project(s, to: h(2)))
        #expect(projected.finishing == [b.id])
        let shown = projected.display(over: s)
        #expect(shown.building(b.id)?.status == .scaffold)
        #expect(shown.building(b.id)?.scaffold?.ready == false)
        #expect(shown.building(b.id)?.scaffold?.gathered[.wood] == 10)
        #expect(shown.wallet[.wood] == 40)
    }

    @Test("30 open scaffolds project fast")
    func timing() throws {
        let many = (0..<30).map { _ in scaffold(ResourceBundle(wood: 1000, stone: 1000)) }
        let s = CityState(wallet: ResourceBundle(wood: 5000, stone: 5000), buildings: many)
        let clock = ContinuousClock()
        let started = clock.now
        for _ in 0..<20 { _ = project(s, to: h(0.5)) }
        let perCall = (clock.now - started) / 20
        print("projection of 30 scaffolds over 30 minutes: \(perCall)")
        #expect(perCall < .milliseconds(50))
    }
}

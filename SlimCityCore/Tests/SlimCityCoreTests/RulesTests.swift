import Foundation
import Testing
@testable import SlimCityCore

@Suite("Badges, hints and onboarding")
struct RulesTests {
    private let data = T.data
    private func ids(_ list: [BadgeInstance]) -> [String] { list.map(\.id) }
    private func scaffold(workers: Int, ready: Bool = false) -> Scaffold {
        Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 1), workers: workers, ready: ready)
    }

    // MARK: badges

    @Test("ready shows the ! on a ready building and on a ready upgrade")
    func ready() {
        let ready = T.building("farm", status: .ready, scaffold: scaffold(workers: 0))
        let upgrade = T.building("farm", scaffold: Scaffold(target: .upgrade("farm.1"), cost: .zero, ready: true))
        #expect(ids(BadgeEvaluator.badges(for: ready, hungry: false, data: data)) == ["ready"])
        #expect(ids(BadgeEvaluator.badges(for: upgrade, hungry: false, data: data)) == ["ready"])
    }

    @Test("needs workers: a scaffold with 0 workers, new or upgrade")
    func needsWorkers() {
        let empty = T.building("farm", status: .scaffold, scaffold: scaffold(workers: 0))
        let staffed = T.building("farm", status: .scaffold, scaffold: scaffold(workers: 1))
        let upgrade = T.building("farm", scaffold: Scaffold(target: .upgrade("farm.1"), cost: .zero, workers: 0))
        #expect(ids(BadgeEvaluator.badges(for: empty, hungry: false, data: data)) == ["needsWorkers"])
        #expect(BadgeEvaluator.badges(for: staffed, hungry: false, data: data).isEmpty)
        #expect(ids(BadgeEvaluator.badges(for: upgrade, hungry: false, data: data)) == ["needsWorkers"])
    }

    @Test("needs food: hungry, with people stationed in an open building")
    func needsFood() {
        let staffed = T.building("farm", stationed: 1)
        let empty = T.building("farm", stationed: 0)
        #expect(ids(BadgeEvaluator.badges(for: staffed, hungry: true, data: data)) == ["needsFood"])
        #expect(BadgeEvaluator.badges(for: staffed, hungry: false, data: data).isEmpty)
        #expect(BadgeEvaluator.badges(for: empty, hungry: true, data: data).isEmpty)
    }

    @Test("several badges can show at once, highest priority first, and nothing otherwise")
    func several() {
        let upgrade = T.building("farm", stationed: 1,
                                 scaffold: Scaffold(target: .upgrade("farm.1"), cost: .zero, workers: 0))
        var readyUpgrade = upgrade
        readyUpgrade.scaffold?.ready = true
        #expect(ids(BadgeEvaluator.badges(for: upgrade, hungry: true, data: data)) == ["needsWorkers", "needsFood"])
        #expect(ids(BadgeEvaluator.badges(for: readyUpgrade, hungry: true, data: data)) == ["ready", "needsFood"])
        #expect(BadgeEvaluator.badges(for: T.building("farm"), hungry: true, data: data).isEmpty)
    }

    @Test("all(in:) lists only buildings that have a badge")
    func allIn() {
        let ready = T.building("farm", status: .ready, scaffold: scaffold(workers: 0))
        let s = CityState(buildings: [ready, T.building("house")])
        #expect(Set(BadgeEvaluator.all(in: s, hungry: false, data: data).keys) == [ready.id])
    }

    // MARK: hints

    @Test("a hint shows for its trigger, once, until Got it")
    func hintOnce() {
        var state = HintState()
        let hint = HintEngine.next(event: "hallPlaced", state: state, data: data)
        #expect(hint?.id == "start")
        state.gotIt("start")
        #expect(HintEngine.next(event: "hallPlaced", state: state, data: data) == nil)
        #expect(HintEngine.next(event: "firstScaffold", state: state, data: data)?.id == "rings")
        #expect(HintEngine.next(event: "nothing", state: state, data: data) == nil)
    }

    @Test("every MVP trigger has a hint")
    func fiveTriggers() {
        for event in ["hallPlaced", "firstScaffold", "scaffoldNoWorkers", "firstReady", "foodZero"] {
            #expect(HintEngine.next(event: event, state: HintState(), data: data) != nil)
        }
    }

    @Test("tips off hides every hint; show all again clears the seen list")
    func tipsSwitch() {
        var state = HintState(seen: ["start"])
        state.turnTipsOff()
        #expect(HintEngine.next(event: "firstScaffold", state: state, data: data) == nil)
        state.setTips(true)
        state.showAllAgain()
        #expect(state.seen.isEmpty)
        #expect(HintEngine.next(event: "hallPlaced", state: state, data: data)?.id == "start")
    }

    // MARK: onboarding

    @Test("the script runs in order and a step with `after` waits for its event")
    func scriptOrder() {
        var state = OnboardingState(script: data.onboarding)
        var kinds: [String] = []
        while let step = state.current { kinds.append(step.kind); state.advance() }
        #expect(kinds == ["intro", "healthAsk", "placeHall", "start"])
        #expect(state.waitingFor == "firstScaffold")
        #expect(!state.isDone)
        state.advance()
        #expect(!state.isDone)
        state.handle(event: "firstScaffold")
        #expect(state.current?.kind == "notificationAsk")
        state.advance()
        #expect(state.isDone)
        #expect(state.current == nil)
    }

    @Test("the default Hall start is done: free, ribbon ready, wallet covers a house")
    func doneStart() throws {
        let state = OnboardingState(script: data.onboarding)
        #expect(state.hallStart?.name == "done")
        let r = try Onboarding.confirmHall(at: GridPosition(column: -1, row: -1), script: data.onboarding, data: data)
        let hall = try #require(r.state.buildings.first)
        #expect(hall.status == .ready && hall.scaffold == nil)
        #expect(r.state.wallet == ResourceBundle(wood: 30, gold: 100))
        #expect(r.state.wallet.canAfford(Pricing.cost(of: data.catalog.definition(for: "house")!, in: r.state, data: data)))
    }

    private func scaffoldScript() throws -> GameData {
        let url = try #require(Bundle.module.url(forResource: "game-data", withExtension: "json"))
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var onboarding = json["onboarding"] as! [String: Any]
        var steps = onboarding["steps"] as! [[String: Any]]
        let i = steps.firstIndex { $0["kind"] as? String == "placeHall" }!
        steps[i]["hallStart"] = "scaffold"
        onboarding["steps"] = steps
        json["onboarding"] = onboarding
        return try GameData.decode(JSONSerialization.data(withJSONObject: json))
    }

    @Test("a data-only swap picks the scaffold start: free Hall scaffold, 1 worker auto-assigned")
    func scaffoldStart() throws {
        let swapped = try scaffoldScript()
        #expect(OnboardingState(script: swapped.onboarding).hallStart?.name == "scaffold")
        let r = try Onboarding.confirmHall(at: GridPosition(column: -1, row: -1), script: swapped.onboarding, data: swapped)
        let hall = try #require(r.state.buildings.first)
        #expect(hall.status == .scaffold)
        #expect(hall.scaffold?.cost == ResourceBundle(wood: 15, gold: 50))
        #expect(hall.scaffold?.workers == 1)
        #expect(r.state.wallet == ResourceBundle(wood: 30, gold: 100))   // placing is free
        #expect(People.summary(r.state, data: swapped).total == 1)
    }
}

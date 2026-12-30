import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()

@MainActor
private func makeVM(store: PersistenceController? = nil) -> CityViewModel {
    CityViewModel(
        data: data, store: store, router: Router(), clock: FixedClock(Date(timeIntervalSince1970: 1_773_576_000)),
        defaults: UserDefaults(suiteName: UUID().uuidString)!)
}

@Suite("Art stages (R25, task 6.1)")
struct ArtStageTests {
    private let staged = data.catalog.definition(for: "farm")!.art      // has stage parts
    private let plain = data.catalog.definition(for: "records")!.art    // none

    private func visual(_ art: BuildingArt, _ status: BuildingStatus, progress: Decimal, ready: Bool = false) -> BuildVisual {
        let scaffold = status == .open ? nil : Scaffold(target: .newBuilding, cost: .zero, ready: ready)
        return ArtPlan.visual(status: status, scaffold: scaffold, art: art, progress: progress)
    }

    @Test("a model with stage parts shows stage k once progress reaches k x 25%")
    func thresholds() {
        #expect(visual(staged, .scaffold, progress: 0) == .scaffold(progress: 0))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.24")!) == .scaffold(progress: 0.24))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.25")!) == .stage(1))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.49")!) == .stage(1))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.5")!) == .stage(2))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.75")!) == .stage(3))
        #expect(visual(staged, .scaffold, progress: Decimal(string: "0.99")!) == .stage(3))
    }

    @Test("a ready or open building shows stage 4, even while an upgrade runs")
    func finished() {
        #expect(visual(staged, .ready, progress: 1) == .stage(4))
        #expect(visual(staged, .open, progress: 1) == .stage(4))
        let upgrading = Scaffold(target: .upgrade("farm.1"), cost: .zero)
        #expect(ArtPlan.visual(status: .open, scaffold: upgrading, art: staged, progress: 0.1) == .stage(4))
    }

    @Test("a building with no stage parts uses the shared scaffold, then its model or box")
    func sharedScaffold() {
        #expect(visual(plain, .scaffold, progress: 0) == .scaffold(progress: 0))
        #expect(visual(plain, .scaffold, progress: Decimal(string: "0.9")!) == .scaffold(progress: 0.9))
        #expect(visual(plain, .ready, progress: 1) == .finished)
        #expect(visual(plain, .open, progress: 1) == .finished)
    }

    @Test("progress outside 0 to 1 is clamped")
    func clamp() {
        #expect(visual(plain, .scaffold, progress: 5) == .scaffold(progress: 1))
        #expect(visual(staged, .scaffold, progress: -1) == .scaffold(progress: 0))
    }

    @Test("the view model picks the visual from the scaffold's gathered share")
    @MainActor
    func fromViewModel() {
        let vm = makeVM()
        let cost = ResourceBundle(wood: 24, gold: 30)
        let half = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: cost, gathered: ResourceBundle(wood: 12, gold: 15), workers: 1))
        #expect(vm.visual(for: half) == .stage(2))
        let records = PlacedBuilding(
            definitionID: "records", anchor: GridPosition(column: 0, row: 0), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: cost, gathered: ResourceBundle(wood: 12, gold: 15), workers: 1))
        #expect(vm.visual(for: records) == .scaffold(progress: 0.5))
        #expect(vm.visual(for: PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: 0, row: 0), status: .ready)) == .stage(4))
    }
}

#if DEBUG
@MainActor
@Suite("Stress scene (task 6.6)")
struct StressSceneTests {
    @Test("30 buildings, mixed stages, none overlapping and all on the grid")
    func thirty() {
        let vm = makeVM()
        #expect(vm.debugLoadStressScene() == 30)
        let all = vm.state.buildings
        #expect(all.count == 30)
        var seen = Set<GridPosition>()
        for b in all {
            let cells = vm.cells(of: b)
            #expect(Grid.isInside(cells, vm.bounds))
            #expect(seen.isDisjoint(with: cells))
            seen.formUnion(cells)
        }
        let kinds = Set(all.map { vm.visual(for: $0) })
        #expect(kinds.count >= 4)                       // finished stage 4 plus several scaffold stages
        #expect(Set(all.map(\.definitionID)) == ["hall", "house", "farm", "mill", "quarry"])
    }

    @Test("the stress scene is never saved or logged")
    func notSaved() throws {
        let store = try PersistenceController(inMemory: true)
        let vm = makeVM(store: store)
        vm.debugLoadStressScene()
        vm.debugAdd(.gold, amount: 5)
        #expect(try store.loadCity() == nil)
        #expect(try store.logEntries().isEmpty)
    }
}
#endif

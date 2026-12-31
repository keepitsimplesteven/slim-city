import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private final class MoveClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ start: Date) { current = start }
    var now: Date { lock.withLock { current } }
    func set(_ date: Date) { lock.withLock { current = date } }
}

@MainActor
@Suite("Live progress: display-only projection")
struct LiveProgressTests {
    private let houseID = UUID()
    private let hallID = UUID()

    /// A saved city: Hall, one house scaffold with a worker and 60 wood in the stockpile, last replayed at t0.
    private func savedStore(cost: ResourceBundle = ResourceBundle(wood: 100)) throws -> PersistenceController {
        let store = try PersistenceController(inMemory: true)
        let hall = PlacedBuilding(id: hallID, definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
        let house = PlacedBuilding(
            id: houseID, definitionID: "house", anchor: GridPosition(column: 2, row: 2), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: cost, workers: 1))
        let city = CityState(wallet: ResourceBundle(food: 100, wood: 60), buildings: [hall, house])
        try store.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion, state: city, trackingStartedAt: t0.addingTimeInterval(-7200),
            lastSyncAt: t0, lastPullAt: t0, lastOpenedDay: DayKey(year: 2026, month: 3, day: 15)))
        for b in [hall, house] { try store.appendLog(TimedChange(time: t0.addingTimeInterval(-7200), change: .placed(b))) }
        return store
    }

    private func viewModel(_ store: PersistenceController, clock: Clock) -> CityViewModel {
        CityViewModel(
            data: data, store: store, router: Router(), clock: clock,
            defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
    }

    @Test("ticks draw more progress but write nothing: state, store and log stay as saved")
    func ticksWriteNothing() throws {
        let store = try savedStore()
        let clock = MoveClock(t0)
        let vm = viewModel(store, clock: clock)
        let savedCity = try #require(try store.loadCity())
        let savedLog = try store.logEntries().count
        let before = vm.state
        for k in 1...5 {
            clock.set(t0.addingTimeInterval(Double(k) * 600))
            vm.tickProjection()
        }
        #expect(vm.state == before)
        #expect(vm.lastPullAt == t0)
        #expect(try store.loadCity() == savedCity)
        #expect(try store.logEntries().count == savedLog)
        let shown = vm.displayState.building(houseID)?.scaffold?.gathered[.wood] ?? 0
        #expect(shown > 0)                                   // 50 minutes at 30 an hour is 25
        #expect(vm.state.building(houseID)?.scaffold?.gathered[.wood] == 0)
        #expect(vm.displayState.wallet[.wood] < vm.state.wallet[.wood])
    }

    @Test("a real sync after ticks gives the same saved city as a sync without ticks")
    func syncAfterTicksMatches() async throws {
        let end = t0.addingTimeInterval(3 * 3600)
        var saved: [CitySnapshot] = []
        for withTicks in [true, false] {
            let store = try savedStore()
            if withTicks {
                let clock = MoveClock(t0)
                let vm = viewModel(store, clock: clock)
                for k in 1...30 {
                    clock.set(t0.addingTimeInterval(Double(k) * 300))
                    vm.tickProjection()
                }
            }
            let fake = FakeHealthProvider(status: .authorized)
            fake.set(Self.day(at: t0.addingTimeInterval(3600)))
            let coordinator = LiveSyncCoordinator(
                provider: fake, store: store, data: data, clock: FixedClock(end), calendar: utc)
            guard case .synced = await coordinator.sync() else { throw SyncFailed() }
            saved.append(try #require(try store.loadCity()))
        }
        let (a, b) = (saved[0], saved[1])
        #expect(a.state == b.state)
        #expect(a.food == b.food)
        #expect(a.lastPullAt == b.lastPullAt)
        #expect(a.lastSyncAt == b.lastSyncAt)
        #expect(a.todayRings == b.todayRings)
        #expect(a.lastOpenedDay == b.lastOpenedDay)
        #expect(a.trackingStartedAt == b.trackingStartedAt)
        #expect(a == b)
        #expect(saved[0].state.building(houseID)?.scaffold?.gathered[.wood] ?? 100 > 0 || saved[0].state.building(houseID)?.status == .ready)
    }
    private static func day(at time: Date) -> HealthDay {
        HealthDay(
            day: DayKey(year: 2026, month: 3, day: 15), moveKilocalories: 250, moveGoalKilocalories: 500,
            exerciseMinutes: 15, exerciseGoalMinutes: 30, standHours: 6, standGoalHours: 12, steps: 5000,
            samples: [
                RawSample(source: .move, start: time, end: time.addingTimeInterval(1800), value: 250),
                RawSample(source: .exercise, start: time, end: time.addingTimeInterval(1800), value: 15),
                RawSample(source: .stand, start: time, end: time.addingTimeInterval(1800), value: 6),
                RawSample(source: .steps, start: time, end: time.addingTimeInterval(1800), value: 5000, userEntered: true),
            ])
    }
    private struct SyncFailed: Error {}

    @Test("a projected finish is reported, and nothing is marked ready")
    func finishReported() throws {
        let store = try savedStore(cost: ResourceBundle(wood: 10))
        let clock = MoveClock(t0.addingTimeInterval(3600))
        let vm = viewModel(store, clock: clock)
        #expect(vm.tickProjection() == true)
        #expect(vm.state.building(houseID)?.status == .scaffold)
        #expect(vm.displayState.building(houseID)?.status == .scaffold)
        #expect(vm.badges[houseID]?.contains { $0.icon.contains("exclamation") } != true)
    }

    @Test("no open scaffold: a tick does nothing and shows the saved state")
    func noScaffold() throws {
        let store = try savedStore()
        let vm = viewModel(store, clock: MoveClock(t0.addingTimeInterval(600)))
        vm.debugReset()
        #expect(vm.tickProjection() == false)
        #expect(vm.displayState == vm.state)
    }
}

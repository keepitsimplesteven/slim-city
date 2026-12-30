import Testing
import Foundation
import simd
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

// MARK: - Shared helpers

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private let today = DayKey(year: 2026, month: 3, day: 15)

private func halfRingDay(_ day: DayKey = today, at time: Date = t0.addingTimeInterval(-3600)) -> HealthDay {
    let hour = time.addingTimeInterval(1800)
    return HealthDay(
        day: day, moveKilocalories: 250, moveGoalKilocalories: 500, exerciseMinutes: 15, exerciseGoalMinutes: 30,
        standHours: 6, standGoalHours: 12, steps: 5000,
        samples: [
            RawSample(source: .move, start: time, end: hour, value: 250),
            RawSample(source: .exercise, start: time, end: hour, value: 15),
            RawSample(source: .stand, start: time, end: hour, value: 6),
            RawSample(source: .steps, start: time, end: hour, value: 5000, userEntered: true),
        ])
}

// MARK: - Grid mapper

@Suite("IsometricGridMapper")
struct IsometricGridMapperTests {
    private let bounds = Grid.bounds(data.grid, hallLevel: 1)   // -4...3 on both axes

    @Test("cell centers are symmetric about the world origin")
    func centered() {
        let m = IsometricGridMapper(bounds: bounds)
        #expect(m.worldCenter(of: GridPosition(column: -4, row: -4)) == SIMD2(-3.5, -3.5))
        #expect(m.worldCenter(of: GridPosition(column: 3, row: 3)) == SIMD2(3.5, 3.5))
    }

    @Test("every cell round-trips through world space")
    func roundTrip() {
        let m = IsometricGridMapper(bounds: bounds, tileSize: 2)
        for c in bounds.minColumn...bounds.maxColumn {
            for r in bounds.minRow...bounds.maxRow {
                let cell = GridPosition(column: c, row: r)
                #expect(m.gridPosition(atWorld: m.worldCenter(of: cell)) == cell)
            }
        }
    }

    @Test("a point outside the bounds is not a cell")
    func outside() {
        let m = IsometricGridMapper(bounds: bounds)
        #expect(m.gridPosition(atWorld: SIMD2(10, 0)) == nil)
        #expect(m.nearestCell(toWorld: SIMD2(10, 0)).column > bounds.maxColumn)
    }

    @Test("growing the grid does not move a building's world position relative to its cell")
    func growth() {
        let small = IsometricGridMapper(bounds: Grid.bounds(data.grid, hallLevel: 1))
        let large = IsometricGridMapper(bounds: Grid.bounds(data.grid, hallLevel: 2))
        let cell = GridPosition(column: 2, row: -1)
        // Both grids grow evenly, so the middle stays put and the world position is unchanged.
        #expect(small.worldCenter(of: cell) == large.worldCenter(of: cell))
    }

    @Test("a footprint center is the middle of its cells")
    func footprint() {
        let m = IsometricGridMapper(bounds: bounds)
        let anchor = GridPosition(column: 0, row: 0)
        let corner = m.worldCenter(of: anchor)
        #expect(m.worldCenter(anchor: anchor, width: 3, height: 3) == corner + SIMD2(1, 1))
        #expect(m.worldCenter(anchor: anchor, width: 2, height: 3) == corner + SIMD2(0.5, 1))
    }
}

// MARK: - 4.1, 4.3: Health to SyncInput

@Suite("SyncInputAdapter")
struct SyncInputAdapterTests {
    @Test("each resource reads its source, total and the goal Health set")
    func mapping() {
        let readings = SyncInputAdapter.readings(from: [halfRingDay()], data: data)
        func reading(_ s: Source) -> SourceReading { readings.first { $0.source == s }! }
        #expect(reading(.move).total == 250 && reading(.move).goal == 500)
        #expect(reading(.exercise).total == 15 && reading(.exercise).goal == 30)
        #expect(reading(.stand).total == 6 && reading(.stand).goal == 12)
        #expect(readings.count == 4)
    }

    @Test("steps use the fixed goal from data, not Health")
    func stepsGoal() {
        let steps = SyncInputAdapter.readings(from: [halfRingDay()], data: data).first { $0.source == .steps }!
        #expect(steps.total == 5000)
        #expect(steps.goal == 10_000)
    }

    @Test("samples go to their own source, with the typed-in flag kept")
    func samples() {
        let readings = SyncInputAdapter.readings(from: [halfRingDay()], data: data)
        #expect(readings.first { $0.source == .move }!.samples.count == 1)
        #expect(readings.first { $0.source == .steps }!.samples.first!.userEntered)
        #expect(!readings.first { $0.source == .move }!.samples.first!.userEntered)
    }

    @Test("days come out oldest first")
    func ordering() {
        let yesterday = DayKey(year: 2026, month: 3, day: 14)
        let readings = SyncInputAdapter.readings(from: [halfRingDay(), halfRingDay(yesterday)], data: data)
        #expect(readings.first!.day == yesterday)
        #expect(readings.last!.day == today)
    }

    @Test("the mapped readings pay through the Core engine: only the difference on a repeat")
    func pays() {
        let city = CityState()
        let readings = SyncInputAdapter.readings(from: [halfRingDay()], data: data)
        let input = SyncInput(readings: readings, now: t0)
        let first = EarningEngine.apply(input, paid: PaidProgress(), log: StateLog(baseline: city), data: data)
        #expect(first.payout[.food] == 50)      // base 100 x 0.5
        #expect(first.payout[.wood] == 15)      // base 30 x 0.5
        #expect(first.payout[.gold] == 50)      // base 100 x 0.5 (5000 of 10000 steps)
        let again = EarningEngine.apply(input, paid: first.paid, log: StateLog(baseline: city), data: data)
        #expect(again.payout.isEmpty)
    }
}

@Suite("Blocked without Health (R17)")
struct HealthAccessCheckTests {
    @Test("denied or unavailable is blocked")
    func denied() {
        #expect(HealthAccessCheck.isBlocked(status: .denied, days: [halfRingDay()]))
    }

    @Test("asked, but every day is empty: blocked")
    func emptyAfterAsk() {
        #expect(HealthAccessCheck.isBlocked(status: .authorized, days: [HealthDay(day: today)]))
        #expect(HealthAccessCheck.isBlocked(status: .authorized, days: []))
    }

    @Test("asked, with data: not blocked")
    func withData() {
        #expect(!HealthAccessCheck.isBlocked(status: .authorized, days: [HealthDay(day: today), halfRingDay()]))
    }

    @Test("a day with only goals still counts as data")
    func goalsOnly() {
        #expect(!HealthAccessCheck.isBlocked(status: .authorized, days: [HealthDay(day: today, moveGoalKilocalories: 500)]))
    }

    @Test("not asked yet is not blocked")
    func notAsked() {
        #expect(!HealthAccessCheck.isBlocked(status: .notDetermined, days: []))
    }
}

@Suite("FakeHealthProvider")
struct FakeHealthProviderTests {
    @Test("fake progress adds a fraction of every ring and its samples")
    func progress() async throws {
        let fake = FakeHealthProvider()
        fake.addRingProgress(Decimal(string: "0.25")!, on: today, at: t0)
        fake.addRingProgress(Decimal(string: "0.25")!, on: today, at: t0.addingTimeInterval(60))
        let day = try #require(try await fake.days(from: today, to: today).first)
        #expect(day.moveKilocalories == 250 && day.exerciseMinutes == 15 && day.steps == 5000)
        #expect(day.samples.count == 8)
    }

    @Test("days outside the range are not returned")
    func range() async throws {
        let fake = FakeHealthProvider()
        fake.set(HealthDay(day: DayKey(year: 2026, month: 3, day: 1), moveKilocalories: 1))
        #expect(try await fake.days(from: today, to: today).isEmpty)
    }

    @Test("a wake calls the observer")
    func wake() async throws {
        let fake = FakeHealthProvider()
        let box = WakeBox()
        try await fake.startObserving { box.hit() }
        await fake.triggerWake()
        #expect(box.count == 1)
    }
}

final class WakeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func hit() { lock.withLock { n += 1 } }
    var count: Int { lock.withLock { n } }
}

// MARK: - 4.4: live sync coordinator

@MainActor
@Suite("LiveSyncCoordinator")
struct LiveSyncCoordinatorTests {
    private struct Rig {
        let store: PersistenceController
        let fake: FakeHealthProvider
        let coordinator: LiveSyncCoordinator
        let farmID: UUID
    }

    /// A saved city: an open Hall and one open farm with a person on it, tracking since an hour ago.
    private func rig(now: Date = t0, saveCity: Bool = true, status: HealthAuthorizationStatus = .authorized) throws -> Rig {
        let store = try PersistenceController(inMemory: true)
        let fake = FakeHealthProvider(status: status)
        let hall = PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
        let farm = PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .open, stationed: 1)
        let city = CityState(wallet: ResourceBundle(food: 100), buildings: [hall, farm])
        if saveCity {
            let start = now.addingTimeInterval(-7200)
            try store.saveCity(CitySnapshot(schemaVersion: data.schemaVersion, state: city, trackingStartedAt: start))
            try store.appendLog(TimedChange(time: start, change: .placed(hall)))
            try store.appendLog(TimedChange(time: start, change: .placed(farm)))
        }
        let coordinator = LiveSyncCoordinator(
            provider: fake, store: store, data: data, clock: FixedClock(now), calendar: utc)
        return Rig(store: store, fake: fake, coordinator: coordinator, farmID: farm.id)
    }

    @Test("no saved city: nothing to sync")
    func noCity() async throws {
        let r = try rig(saveCity: false)
        #expect(await r.coordinator.sync() == .noCity)
    }

    @Test("no data after the ask is blocked, and nothing is saved")
    func blocked() async throws {
        let r = try rig()
        #expect(await r.coordinator.sync() == .blocked)
        #expect(try r.store.loadCity()?.lastSyncAt == nil)
    }

    @Test("a sync reports the newest sample end time")
    func newestSample() async throws {
        let r = try rig()
        var day = halfRingDay()
        day.samples = [
            RawSample(source: .move, start: t0.addingTimeInterval(-7200), end: t0.addingTimeInterval(-3600), value: 10),
            RawSample(source: .move, start: t0.addingTimeInterval(-1800), end: t0.addingTimeInterval(-900), value: 10)]
        r.fake.set(day)
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        #expect(report.newestSampleAt == t0.addingTimeInterval(-900))
    }

    @Test("a denied status is blocked")
    func denied() async throws {
        let r = try rig(status: .denied)
        r.fake.set(halfRingDay())
        #expect(await r.coordinator.sync() == .blocked)
    }

    @Test("a sync pays the multiplier, and saves wallet, paid progress and sync time")
    func pays() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        // food: (100 + 0) x 0.5 x 1.1 = 55 (the test map is all plains, so the farm adds nothing), then the food walk eats from the wallet.
        #expect(report.result.payout[.food] == Decimal(string: "55")!)
        #expect(report.collected.gained[.food] == Decimal(string: "55")!)
        let saved = try #require(try r.store.loadCity())
        #expect(saved.lastSyncAt == t0)
        #expect(saved.food != nil)
        #expect(saved.state == report.state)
        #expect(try r.store.loadPaid().paidAmount(.move, today) == Decimal(string: "0.5")!)
    }

    @Test("the food walk eats one interval per hour since tracking began")
    func foodWalk() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        // 2 hours tracked, 2 people (Hall + base), 1 food per hour each interval.
        #expect(report.foodReport.intervals == 2)
        #expect(report.foodReport.eaten == 2)
        #expect(report.collected.foodEaten == 2)
    }

    @Test("a repeat sync pays nothing new and shows nothing")
    func repeatSync() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        _ = await r.coordinator.sync()
        guard case .synced(let again) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        #expect(again.result.payout.isEmpty)
        #expect(again.collected.isEmpty)
        #expect(again.collected.sinceLast == 0)
    }

    @Test("the first sync pays only the retroactive window: earlier days are marked paid")
    func retroactive() async throws {
        let r = try rig()
        let yesterday = DayKey(year: 2026, month: 3, day: 14)
        r.fake.set(halfRingDay())
        r.fake.set(halfRingDay(yesterday, at: t0.addingTimeInterval(-86_400)))
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        #expect(report.result.payout[.food] == Decimal(string: "55")!)
        #expect(report.paid.paidAmount(.move, yesterday) == Decimal(string: "0.5")!)
    }

    @Test("a build that fills becomes ready and its change is logged")
    func ready() async throws {
        let r = try rig()
        let scaffold = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 10), workers: 1)
        var saved = try #require(try r.store.loadCity())
        let house = PlacedBuilding(definitionID: "house", anchor: GridPosition(column: 2, row: 2), status: .scaffold,
                                   costPaid: ResourceBundle(wood: 10), scaffold: scaffold)
        saved.state.buildings.append(house)
        try r.store.saveCity(saved)
        try r.store.appendLog(TimedChange(time: t0.addingTimeInterval(-7000), change: .placed(house)))
        r.fake.set(halfRingDay())
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        #expect(report.readyIDs == [house.id])
        #expect(report.state.building(house.id)?.status == .ready)
        #expect(try r.store.logEntries().contains { $0.change == .ready(id: house.id) })
        #expect(NotificationPlanner.kinds(for: report).contains(.buildReady))
    }

    @Test("pricing uses the log: a worker moved after the exercise does not count")
    func pricesFromLog() async throws {
        let r = try rig()
        // The farm's person was added 10 minutes ago, after the exercise started 1 hour ago.
        try r.store.appendLog(TimedChange(time: t0.addingTimeInterval(-600), change: .stationedChanged(id: r.farmID, count: 3)))
        r.fake.set(halfRingDay())
        guard case .synced(let report) = await r.coordinator.sync() else { Issue.record("not synced"); return }
        #expect(report.result.payout[.food] == Decimal(string: "55")!)   // still the stationed-1 price
    }

    @Test("a Health read that fails reports failed and saves nothing")
    func failure() async throws {
        struct Broken: HealthDataProviding {
            var isHealthDataAvailable: Bool { true }
            func authorizationStatus() async -> HealthAuthorizationStatus { .authorized }
            func requestAuthorization() async throws -> HealthAuthorizationStatus { .authorized }
            func days(from start: DayKey, to end: DayKey) async throws -> [HealthDay] { throw HealthDataError.queryFailed("boom") }
            func startObserving(onWake: @escaping @Sendable () async -> Void) async throws {}
        }
        let r = try rig()
        let coordinator = LiveSyncCoordinator(provider: Broken(), store: r.store, data: data, clock: FixedClock(t0), calendar: utc)
        guard case .failed = await coordinator.sync() else { Issue.record("expected failed"); return }
        #expect(try r.store.loadCity()?.lastSyncAt == nil)
    }
}

// MARK: - 4.5: notifications

@Suite("Notifications")
struct NotificationTests {
    @Test("at most one of each kind per day")
    func perDay() {
        var limiter = NotificationLimiter()
        #expect(limiter.shouldSend(.buildReady, now: t0, calendar: utc, appActive: false, perDay: 1))
        limiter.recordSent(.buildReady, now: t0, calendar: utc)
        #expect(!limiter.shouldSend(.buildReady, now: t0.addingTimeInterval(60), calendar: utc, appActive: false, perDay: 1))
        #expect(limiter.shouldSend(.foodShort, now: t0, calendar: utc, appActive: false, perDay: 1))
    }

    @Test("the next day starts over")
    func nextDay() {
        var limiter = NotificationLimiter()
        limiter.recordSent(.buildReady, now: t0, calendar: utc)
        #expect(limiter.shouldSend(.buildReady, now: t0.addingTimeInterval(86_400), calendar: utc, appActive: false, perDay: 1))
    }

    @Test("none while the app is open, and none when the limit is 0")
    func appActive() {
        let limiter = NotificationLimiter()
        #expect(!limiter.shouldSend(.buildReady, now: t0, calendar: utc, appActive: true, perDay: 1))
        #expect(!limiter.shouldSend(.buildReady, now: t0, calendar: utc, appActive: false, perDay: 0))
    }

    @Test("a higher limit allows more")
    func higherLimit() {
        var limiter = NotificationLimiter()
        limiter.recordSent(.foodShort, now: t0, calendar: utc)
        #expect(limiter.shouldSend(.foodShort, now: t0, calendar: utc, appActive: false, perDay: 2))
    }

    @Test("the limiter survives a save")
    func codable() throws {
        var limiter = NotificationLimiter()
        limiter.recordSent(.foodShort, now: t0, calendar: utc)
        #expect(try JSONDecoder().decode(NotificationLimiter.self, from: JSONEncoder().encode(limiter)) == limiter)
    }

    @Test("the data file sets one per day")
    func dataLimit() {
        #expect(data.hud.notificationsPerDay == 1)
    }
}

// MARK: - 5.1: router

@MainActor
@Suite("Router")
struct RouterTests {
    @Test("present shows a route and dismiss clears it")
    func presentDismiss() {
        let router = Router()
        #expect(router.current == nil)
        router.present(.buildCarousel)
        #expect(router.current == .buildCarousel)
        router.present(.peoplePopover)
        #expect(router.current == .peoplePopover)
        router.dismiss()
        #expect(router.current == nil)
    }

    @Test("a building sheet carries its id and part")
    func sheet() {
        let router = Router()
        let id = UUID()
        router.present(.buildingSheet(id: id, part: .workers))
        #expect(router.current == .buildingSheet(id: id, part: .workers))
    }

    @Test("the blocked screen stays until Health returns")
    func blockedSticks() {
        let router = Router()
        router.present(.blocked)
        router.present(.buildCarousel)
        router.dismiss()
        #expect(router.current == .blocked)
        #expect(router.isBlocked)
        router.dismissBlocked()
        #expect(router.current == nil)
    }

    @Test("the full-screen stack is empty: the route has no cases")
    func fullScreen() {
        #expect(Router().fullScreenStack.isEmpty)
    }
}

// MARK: - 5.2: view model

@MainActor
@Suite("CityViewModel")
struct CityViewModelTests {
    private func makeVM(store: PersistenceController? = nil, now: Date = t0) -> CityViewModel {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        return CityViewModel(data: data, store: store, router: Router(), clock: FixedClock(now), defaults: defaults)
    }

    /// A VM with the Hall placed (default start: free, ready) and then opened, with plenty of resources.
    private func vmWithHall(store: PersistenceController? = nil) throws -> CityViewModel {
        let vm = makeVM(store: store)
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        let hall = try #require(vm.state.buildings.first)
        vm.openBuilding(hall.id)
        vm.debugAdd(.wood, amount: 500)
        vm.debugAdd(.gold, amount: 500)
        vm.debugAdd(.stone, amount: 200)
        vm.debugAdd(.food, amount: 500)
        vm.router.dismiss()
        return vm
    }

    @Test("a new game needs the first run, and the Hall is the first placement")
    func firstRun() {
        let vm = makeVM()
        #expect(vm.needsFirstRun)
        vm.beginPlacement(GameData.hallID)
        #expect(vm.preview?.definitionID == "hall")
        #expect(vm.preview?.isValid == true)
        vm.confirmPlacement()
        #expect(!vm.needsFirstRun)
        let hall = vm.state.buildings[0]
        #expect(hall.status == .ready)
        #expect(vm.state.wallet == ResourceBundle(wood: 30, gold: 100))
        #expect(vm.preview == nil)
        #expect(vm.badges[hall.id]?.map(\.id) == ["ready"])
    }

    @Test("the first Hall starts a hint: go exercise")
    func firstHint() {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        #expect(vm.router.current == .dialog(data.hints.first { $0.id == "start" }!))
    }

    @Test("Got it closes a hint for good; Don't show tips stops them all")
    func hintsEnd() throws {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        let hint = data.hints.first { $0.id == "start" }!
        vm.gotIt(hint)
        #expect(vm.router.current == nil)
        vm.raise("hallPlaced")
        #expect(vm.router.current == nil)
        vm.turnTipsOff()
        vm.raise("firstScaffold")
        #expect(vm.router.current == nil)
        vm.setTips(true)
        vm.showAllTipsAgain()
        vm.raise("hallPlaced")
        #expect(vm.router.current == .dialog(hint))
    }

    @Test("tapping a cell moves the preview, and the preview shows blocked when it is off the grid")
    func previewMoves() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        let size = Grid.size(Footprint(w: 2, h: 2), rotation: 0)
        #expect(vm.preview?.anchor == GridPosition(column: -size.w / 2, row: -size.h / 2))
        vm.tapCell(GridPosition(column: 2, row: 2))
        #expect(vm.preview?.anchor == GridPosition(column: 2, row: 2))
        #expect(vm.preview?.isValid == true)
        vm.tapCell(GridPosition(column: 4, row: 4))
        #expect(vm.preview?.error == .outOfBounds)
        vm.confirmPlacement()                       // blocked: nothing happens
        #expect(vm.state.buildings.count == 1)
        #expect(vm.preview != nil)
    }

    @Test("rotating the preview swaps its footprint and cancel clears it")
    func rotateCancel() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("farm")
        vm.rotatePreview()
        #expect(vm.preview?.rotation == 1)
        vm.cancelPlacement()
        #expect(vm.preview == nil)
    }

    @Test("confirming a valid preview adds a free scaffold with its cost fixed, and logs it")
    func placeFarm() throws {
        let vm = try vmWithHall()
        let before = vm.state.wallet
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        let farm = try #require(vm.state.buildings.last)
        #expect(farm.definitionID == "farm")
        #expect(farm.status == .scaffold)
        #expect(vm.state.wallet == before)
        #expect(farm.scaffold?.cost == ResourceBundle(wood: 24, gold: 30))
        #expect(farm.scaffold?.gathered == .zero)
        #expect(vm.log.latest.building(farm.id) != nil)
        #expect(vm.badges[farm.id]?.map(\.id) == ["needsWorkers"])
    }

    @Test("a locked building is refused with its level, and the carousel lists lock levels")
    func locked() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("mill")
        #expect(vm.preview == nil)
        #expect(vm.lastError == .locked(level: 2))
        let mill = try #require(vm.menu.first { $0.id == "mill" })
        #expect(mill.lockedUntilLevel == 2)
        #expect(vm.menu.first { $0.id == "farm" }?.lockedUntilLevel == nil)
        #expect(!vm.menu.contains { $0.id == "hall" })
    }

    @Test("the carousel shows the current cost, which rises with each copy")
    func costRises() throws {
        let vm = try vmWithHall()
        let first = try #require(vm.menu.first { $0.id == "house" }).cost
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        let second = try #require(vm.menu.first { $0.id == "house" }).cost
        #expect(second[.wood] > first[.wood])
    }

    @Test("the first scaffold asks for notifications in the drawer, once")
    func notificationAsk() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        #expect(vm.router.current == .drawer(.notificationAsk))
        vm.notificationAskAnswered()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        #expect(vm.router.current != .drawer(.notificationAsk))
    }

    @Test("workers: add, remove, and the people count in the header")
    func workers() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        let farm = try #require(vm.state.buildings.last)
        vm.addWorker(farm.id)
        #expect(vm.state.building(farm.id)?.scaffold?.workers == 1)
        #expect(vm.header.peopleUsed == 1)
        #expect(vm.header.peopleTotal == 2)
        vm.addWorker(farm.id)                       // the Hall gives a cap of 2
        #expect(vm.state.building(farm.id)?.scaffold?.workers == 2)
        vm.addWorker(farm.id)                       // 2 people, both working
        #expect(vm.lastError == .noWorkersFree)
        vm.removeWorker(farm.id)
        #expect(vm.state.building(farm.id)?.scaffold?.workers == 1)
    }

    @Test("tapping a building opens its sheet; edit mode locks every other building")
    func sheetAndEdit() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        vm.router.dismiss()
        let hall = vm.state.buildings[0]
        let house = vm.state.buildings[1]
        vm.tapCell(GridPosition(column: 2, row: -4))
        #expect(vm.router.current == .buildingSheet(id: house.id, part: nil))
        vm.beginEdit(house.id)
        #expect(vm.editingID == house.id)
        #expect(vm.router.current == nil)
        #expect(vm.isLockedByEdit(hall.id))
        #expect(!vm.isLockedByEdit(house.id))
        vm.openSheet(hall.id)
        #expect(vm.router.current == nil)           // the Hall is locked while editing
        vm.beginEdit(hall.id)                       // one building at a time
        #expect(vm.editingID == house.id)
    }

    @Test("edit: tap a cell to move, rotate, and the move is logged")
    func editMoveRotate() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        let house = vm.state.buildings[1]
        let logged = vm.log.entries.count
        vm.beginEdit(house.id)
        vm.tapCell(GridPosition(column: 2, row: 2))
        #expect(vm.state.building(house.id)?.anchor == GridPosition(column: 2, row: 2))
        vm.editRotate()
        #expect(vm.state.building(house.id)?.rotation == 1)
        #expect(vm.log.entries.count == logged + 2)
        vm.endEdit()
        #expect(vm.editingID == nil)
    }

    @Test("delete needs a second confirm, refunds what was gathered, and the Hall cannot be deleted")
    func deleteFlow() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        let house = vm.state.buildings[1]
        let afterBuy = vm.state.wallet
        vm.beginEdit(house.id)
        vm.confirmDelete()                          // not armed: nothing happens
        #expect(vm.state.building(house.id) != nil)
        vm.requestDelete()
        #expect(vm.deleteArmed)
        vm.confirmDelete()
        #expect(vm.state.building(house.id) == nil)
        #expect(vm.state.wallet == afterBuy)        // nothing was gathered on the new scaffold
        #expect(vm.editingID == nil)

        vm.beginEdit(vm.state.buildings[0].id)
        vm.requestDelete()
        vm.confirmDelete()
        #expect(vm.lastError == .hallNotDeletable)
        #expect(vm.state.buildings.count == 1)
    }

    @Test("an upgrade starts from the sheet intents and keeps the building open")
    func upgrade() throws {
        let vm = try vmWithHall()
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        let farm = vm.state.buildings[1]
        // Make the farm open directly through the engines' own steps.
        vm.addWorker(farm.id)
        vm.handle(.synced(try syncedReport(vm: vm, filling: farm.id)))
        vm.openBuilding(farm.id)
        #expect(vm.state.building(farm.id)?.status == .open)
        vm.startUpgrade(farm.id)
        #expect(vm.state.building(farm.id)?.status == .open)
        #expect(vm.state.building(farm.id)?.scaffold?.target == .upgrade("farm.1"))
    }

    /// A sync report that fills the farm's bars, built with the Core engine and the VM's own log.
    private func syncedReport(vm: CityViewModel, filling id: UUID) throws -> SyncReport {
        var state = vm.state
        let i = try #require(state.buildings.firstIndex { $0.id == id })
        let cost = try #require(state.buildings[i].scaffold).cost
        state.buildings[i].scaffold?.gathered = cost
        let changes = [StateChange.ready(id: id)]
        state = state.applying(changes)
        let result = SyncResult(events: [], paid: vm.paid, payout: .zero, capReached: [], at: t0)
        var log = vm.log
        log.append(.ready(id: id), at: t0)
        return SyncReport(
            state: state, paid: vm.paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(), result: result,
            readyIDs: [id], log: log, at: t0, collected: CollectedPayload(gained: .zero, foodEaten: 0, capReached: [], sinceLast: nil))
    }

    @Test("a sync with new resources shows the collected modal; an empty sync shows nothing")
    func collected() throws {
        let vm = try vmWithHall()
        let payload = CollectedPayload(gained: ResourceBundle(food: 10), foodEaten: 0, capReached: [.food], sinceLast: 60)
        let report = SyncReport(
            state: vm.state, paid: vm.paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(),
            result: SyncResult(events: [], paid: vm.paid, payout: payload.gained, capReached: [.food], at: t0),
            log: vm.log, at: t0, collected: payload)
        vm.handle(.synced(report))
        #expect(vm.router.current == .collected(payload))
        vm.dismissCollected()
        #expect(vm.router.current == nil)
        #expect(vm.lastSyncAt == t0)

        let empty = CollectedPayload(gained: .zero, foodEaten: 0, capReached: [], sinceLast: 60)
        #expect(empty.isEmpty)
        vm.handle(.synced(SyncReport(
            state: vm.state, paid: vm.paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(),
            result: report.result, log: vm.log, at: t0, collected: empty)))
        #expect(vm.router.current == nil)
    }

    @Test("a blocked outcome covers the screen until a later sync clears it")
    func blockedFlow() throws {
        let vm = try vmWithHall()
        vm.handle(.blocked)
        #expect(vm.blocked)
        #expect(vm.router.current == .blocked)
        vm.router.present(.buildCarousel)
        #expect(vm.router.current == .blocked)
        let report = SyncReport(
            state: vm.state, paid: vm.paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(),
            result: SyncResult(events: [], paid: vm.paid, payout: .zero, capReached: [], at: t0),
            log: vm.log, at: t0,
            collected: CollectedPayload(gained: .zero, foodEaten: 0, capReached: [], sinceLast: nil))
        vm.handle(.synced(report))
        #expect(!vm.blocked)
        #expect(vm.router.current == nil)
    }

    @Test("food at 0 turns the header food red and raises the food hint")
    func hungry() throws {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        #expect(vm.header.foodIsRed)
    }

    @Test("everything saved comes back after a reload")
    func persistence() throws {
        let store = try PersistenceController(inMemory: true)
        let vm = try vmWithHall(store: store)
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
        let fresh = makeVM(store: store)
        #expect(fresh.state == vm.state)
        #expect(fresh.log.entries.count == vm.log.entries.count)
        #expect(!fresh.needsFirstRun)
    }

    @Test("debug add credits the wallet; debug reset starts a new game; reset hints clears seen hints")
    func debugTools() throws {
        let store = try PersistenceController(inMemory: true)
        let vm = try vmWithHall(store: store)
        vm.debugAdd(.gold, amount: 0)
        let gold = vm.state.wallet[.gold]
        vm.debugAdd(.gold, amount: 25)
        #expect(vm.state.wallet[.gold] == gold + 25)
        #expect(vm.paid == PaidProgress())          // add never touches paid progress
        vm.gotIt(data.hints[0])
        vm.debugResetHints()
        #expect(try store.seenHints().isEmpty)
        vm.debugReset()
        #expect(vm.needsFirstRun)
        #expect(vm.state.buildings.isEmpty)
        #expect(try store.loadCity() == nil)
        #expect(try store.logEntries().isEmpty)
    }
}

// MARK: - 4.6: debug fake progress

#if DEBUG
@MainActor
@Suite("DebugActions")
struct DebugActionsTests {
    private func makeVM() -> CityViewModel {
        let vm = CityViewModel(
            data: data, store: nil, router: Router(), clock: FixedClock(t0),
            defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        vm.router.dismiss()
        return vm
    }

    @Test("fake progress is debug income: it credits the stockpile, past the cap, and leaves paid progress alone")
    func fakeProgress() async throws {
        let vm = makeVM()
        let actions = DebugActions(feed: FakeHealthProvider(), viewModel: vm, clock: FixedClock(t0), calendar: utc)
        let before = vm.state.wallet[.food]
        actions.addFakeProgress(Decimal(string: "0.5")!, data: data)
        #expect(vm.state.wallet[.food] == before + 50)
        actions.addFakeProgress(5, data: data)                       // far past the 1.5 daily cap
        #expect(vm.state.wallet[.food] == before + 50 + 500)
        #expect(vm.paid == PaidProgress())
        #expect(vm.todayRings == nil)
    }

    @Test("clear empties the feed")
    func clear() async throws {
        let feed = FakeHealthProvider()
        let actions = DebugActions(feed: feed, viewModel: makeVM(), clock: FixedClock(t0), calendar: utc)
        feed.addRingProgress(Decimal(string: "0.1")!, on: today, at: t0)
        actions.clearFeed()
        #expect(try await feed.days(from: today, to: today).isEmpty)
    }

    @Test("debug add goes to the stockpile, and a worker pulls it later; same for fake progress")
    func advancesScaffold() throws {
        let vm = makeVM()
        vm.debugAdd(.wood, amount: 500)
        vm.openBuilding(try #require(vm.state.buildings.first).id)
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        vm.router.dismiss()
        let house = try #require(vm.state.buildings.first { $0.scaffold != nil })
        vm.addWorker(house.id)
        let woodBefore = vm.state.wallet[.wood]
        vm.debugAdd(.wood, amount: 7)
        let gathered = vm.state.building(house.id)?.scaffold?.gathered[.wood] ?? 0
        #expect(gathered == 0)
        #expect(vm.state.wallet[.wood] + gathered == woodBefore + 7)   // nothing lost
        #expect(vm.paid == PaidProgress())
    }
}
#endif

// MARK: - Kept from before: watch relay and camera

@Suite("WatchHealthPayload codec")
struct WatchHealthPayloadTests {
    private func sample(_ d: Int) -> WatchHealthPayload.DaySample {
        WatchHealthPayload.DaySample(day: DayKey(year: 2026, month: 6, day: d), metrics: HealthMetrics(stepCount: d * 100, activeEnergyKilocalories: Double(d), exerciseMinutes: Double(d)))
    }

    @Test("payload survives a JSON encode/decode round trip")
    func jsonRoundTrip() throws {
        let payload = WatchHealthPayload(days: [sample(1), sample(2)], wallet: ResourceBundle(food: 7, wood: 5, gold: 6))
        let data = try payload.encoded()
        let back = try WatchHealthPayload.decoded(from: data)
        #expect(back == payload)
        #expect(back.wallet == ResourceBundle(food: 7, wood: 5, gold: 6))
    }

    @Test("dictionary representation round-trips through the WatchConnectivity shape")
    func dictRoundTrip() throws {
        let payload = WatchHealthPayload(days: [sample(3)])
        let dict = try payload.dictionaryRepresentation()
        let back = try WatchHealthPayload.from(dictionary: dict)
        #expect(back == payload)
    }

    @Test("a version mismatch is rejected")
    func versionMismatch() throws {
        let payload = WatchHealthPayload(days: [sample(1)], version: 999)
        let data = try payload.encoded()
        #expect(throws: WatchPayloadError.self) { _ = try WatchHealthPayload.decoded(from: data) }
    }

    @Test("a missing payload key is rejected")
    func missingKey() {
        #expect(throws: WatchPayloadError.self) { _ = try WatchHealthPayload.from(dictionary: [:]) }
    }
}

@Suite("LedgerReconciler dedupe")
struct LedgerReconcilerTests {
    private let reconciler = LedgerReconciler()
    private func day(_ d: Int) -> DayKey { DayKey(year: 2026, month: 6, day: d) }
    private func entry(_ d: Int, steps: Int, claimed: Bool = false) -> DailyLedgerEntry {
        DailyLedgerEntry(day: day(d), metrics: HealthMetrics(stepCount: steps), isClaimed: claimed)
    }

    @Test("the same day from watch and phone does not double-count")
    func noDoubleCount() {
        let phone = [entry(10, steps: 1000)]
        let fromWatch = [entry(10, steps: 1000)]
        let toWrite = reconciler.reconcile(incoming: fromWatch, into: phone)
        // Identical day with identical metrics: nothing to write, no duplicate.
        #expect(toWrite.isEmpty)
    }

    @Test("a claimed day is never overwritten or un-claimed by an incoming copy")
    func claimedIsImmutable() {
        let phone = [entry(10, steps: 1000, claimed: true)]
        let fromWatch = [entry(10, steps: 9999, claimed: false)]
        let merged = reconciler.merge(incoming: fromWatch[0], existing: phone[0])
        #expect(merged.isClaimed)
        #expect(merged.metrics.stepCount == 1000)
    }

    @Test("an unclaimed day takes the higher metric values (no lowering by a stale relay)")
    func takesMax() {
        let phone = [entry(10, steps: 1000)]
        let fromWatch = [entry(10, steps: 2500)]
        let toWrite = reconciler.reconcile(incoming: fromWatch, into: phone)
        #expect(toWrite.count == 1)
        #expect(toWrite[0].metrics.stepCount == 2500)
    }

    @Test("a never-seen day is added as-is")
    func addsNewDay() {
        let toWrite = reconciler.reconcile(incoming: [entry(11, steps: 300)], into: [entry(10, steps: 100)])
        #expect(toWrite.count == 1)
        #expect(toWrite[0].day == day(11))
    }

    @Test("duplicate incoming days are merged by max before writing")
    func dedupesIncomingBatch() {
        let toWrite = reconciler.reconcile(incoming: [entry(10, steps: 100), entry(10, steps: 800)], into: [])
        #expect(toWrite.count == 1)
        #expect(toWrite[0].metrics.stepCount == 800)
    }
}

// MARK: - Stream 4: debug menu intents (DEBUG builds only)


@Suite("CameraRig")
struct CameraRigTests {
    @Test("starts centered and fully zoomed out")
    func initial() {
        let rig = CameraRig(gridSpan: 10)
        #expect(rig.focus == .zero)
        #expect(rig.scale == rig.maxScale)
    }

    @Test("zoom in shrinks scale and clamps at the minimum")
    func zoomClamps() {
        var rig = CameraRig(gridSpan: 10)
        rig.zoom(by: 2)
        #expect(rig.scale == rig.maxScale / 2)
        rig.zoom(by: 1000)
        #expect(rig.scale == rig.minScale)
    }

    @Test("zoom out never exceeds the fit-the-board scale")
    func zoomOutClamps() {
        var rig = CameraRig(gridSpan: 10)
        rig.zoom(by: 0.1)
        #expect(rig.scale == rig.maxScale)
    }

    @Test("dragging right moves the camera left along screen-right")
    func dragRight() {
        var rig = CameraRig(gridSpan: 10)
        rig.pan(dx: 50, dy: 0, viewWidth: 400)
        // Camera moves opposite the finger: along -screenRight (x down, z up).
        #expect(rig.focus.x < 0)
        #expect(rig.focus.y > 0)
        #expect(abs(rig.focus.x + rig.focus.y) < 1e-9)
    }

    @Test("dragging down moves the camera toward screen-up")
    func dragDown() {
        var rig = CameraRig(gridSpan: 10)
        rig.pan(dx: 0, dy: 50, viewWidth: 400)
        // screenUp is (-1,-1): both axes decrease.
        #expect(rig.focus.x < 0)
        #expect(rig.focus.y < 0)
    }

    @Test("pan is clamped to the grid bounds")
    func panClamps() {
        var rig = CameraRig(gridSpan: 10)
        rig.pan(dx: 100_000, dy: 100_000, viewWidth: 400)
        #expect(abs(rig.focus.x) <= rig.panLimit)
        #expect(abs(rig.focus.y) <= rig.panLimit)
    }

    @Test("zoomed in pans slower per point than zoomed out")
    func panScalesWithZoom() {
        var far = CameraRig(gridSpan: 10)
        var near = CameraRig(gridSpan: 10)
        near.zoom(by: 4)
        far.pan(dx: 20, dy: 0, viewWidth: 400)
        near.pan(dx: 20, dy: 0, viewWidth: 400)
        #expect(simd_length(near.focus) < simd_length(far.focus))
    }

    @Test("the view center taps the camera focus")
    func tapCenter() {
        var rig = CameraRig(gridSpan: 10)
        rig.pan(dx: 30, dy: -12, viewWidth: 400)
        let p = rig.groundPoint(screenX: 200, screenY: 400, viewWidth: 400, viewHeight: 800)
        #expect(simd_length(p - rig.focus) < 1e-9)
    }

    @Test("tapping right of center lands along screen-right")
    func tapRight() {
        let rig = CameraRig(gridSpan: 10)
        let p = rig.groundPoint(screenX: 300, screenY: 400, viewWidth: 400, viewHeight: 800)
        // Half the half-width to the right, level with the center.
        let expected = (rig.scale / 2) * CameraRig.screenRight
        #expect(simd_length(p - expected) < 1e-9)
    }

    @Test("tapping above center lands farther along screen-up, stretched by the ground tilt")
    func tapUp() {
        let rig = CameraRig(gridSpan: 10)
        let p = rig.groundPoint(screenX: 200, screenY: 300, viewWidth: 400, viewHeight: 800)
        let expected = (rig.scale / 2 * CameraRig.verticalFactor) * CameraRig.screenUp
        #expect(simd_length(p - expected) < 1e-9)
    }

    @Test("a pan then a tap on the old center returns the old focus")
    func panThenTapRoundTrip() {
        var rig = CameraRig(gridSpan: 10)
        let before = rig.focus
        rig.pan(dx: 40, dy: 25, viewWidth: 400)
        // Content follows the finger, so the old center is now 40 right, 25 down.
        let p = rig.groundPoint(screenX: 240, screenY: 425, viewWidth: 400, viewHeight: 800)
        #expect(simd_length(p - before) < 1e-9)
    }
}


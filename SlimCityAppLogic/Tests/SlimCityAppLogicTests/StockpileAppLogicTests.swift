import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

// Stockpile construction, app layer (slice e): the sync coordinator's new order
// (earn -> replay -> log -> save), the overnight report, today's rings, and the
// view model's status, causes, scaffold cap and instant mode.

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private let today = DayKey(year: 2026, month: 3, day: 15)
private let yesterday = DayKey(year: 2026, month: 3, day: 14)
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// Half of each ring today, earned half an hour before the hour mark: move 250/500,
/// exercise 15/30, stand 6/12, steps 5000/10000. One event per resource, at `time + 30 min`.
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

/// A clock a test can move forward.
private final class TickClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    init(_ start: Date) { current = start }
    var now: Date { lock.withLock { current } }
    func advance(hours: Double) { lock.withLock { current = current.addingTimeInterval(hours * 3600) } }
}

// MARK: - Coordinator

@MainActor
@Suite("LiveSyncCoordinator: stockpile order")
struct StockpileSyncTests {
    private struct Rig {
        let store: PersistenceController
        let fake: FakeHealthProvider
        let coordinator: LiveSyncCoordinator
        let scaffoldID: UUID
    }

    /// An open Hall, an open farm, and one house scaffold with `workers`, tracked since 2 hours ago.
    private func rig(
        cost: ResourceBundle = ResourceBundle(wood: 100), workers: Int = 1, wallet: ResourceBundle = ResourceBundle(food: 100),
        lastSync: Date? = nil, lastOpenedDay: DayKey? = nil, now: Date = t0, trackedFor: TimeInterval = 7200
    ) throws -> Rig {
        let store = try PersistenceController(inMemory: true)
        let fake = FakeHealthProvider(status: .authorized)
        let hall = PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
        let farm = PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .open, stationed: 1)
        let house = PlacedBuilding(
            definitionID: "house", anchor: GridPosition(column: 2, row: 2), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: cost, workers: workers))
        let city = CityState(wallet: wallet, buildings: [hall, farm, house])
        let start = now.addingTimeInterval(-trackedFor)
        try store.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion, state: city, trackingStartedAt: start, lastSyncAt: lastSync,
            lastPullAt: lastSync, lastOpenedDay: lastOpenedDay))
        for b in [hall, farm, house] { try store.appendLog(TimedChange(time: start, change: .placed(b))) }
        let coordinator = LiveSyncCoordinator(
            provider: fake, store: store, data: data, clock: FixedClock(now), calendar: utc)
        return Rig(store: store, fake: fake, coordinator: coordinator, scaffoldID: house.id)
    }

    private func sync(_ r: Rig) async throws -> SyncReport {
        guard case .synced(let report) = await r.coordinator.sync() else { throw SyncFailed() }
        return report
    }
    private struct SyncFailed: Error {}

    @Test("earned wood goes to the stockpile; the worker pulls what the scaffold needs")
    func earnedFirst() async throws {
        let r = try rig(cost: ResourceBundle(wood: 10))
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        #expect(report.readyIDs == [r.scaffoldID])
        let gain = try #require(report.collected.scaffoldGains.first)
        #expect(gain.earned == .zero)
        #expect(gain.pulled == ResourceBundle(wood: 10))
        #expect(report.collected.toStockpile[.wood] == 15)         // all 15 earned; the worker pulled 10 of it
        #expect(report.state.wallet[.wood] == 5)
        #expect(report.state.building(r.scaffoldID)?.status == .open)
        #expect(report.collected.gained[.wood] == 15)
    }

    @Test("workers pull from the stockpile over the gap at their own pace")
    func pulls() async throws {
        let r = try rig(wallet: ResourceBundle(food: 100, wood: 60))
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        // 720 a day is 30 an hour for one worker: 45 before the earn (1.5 h), 15 after (0.5 h). The 15 earned go to stock.
        let gain = try #require(report.collected.scaffoldGains.first)
        #expect(gain.earned == .zero)
        #expect(gain.pulled[.wood] == 60)
        #expect(report.state.building(r.scaffoldID)?.scaffold?.gathered[.wood] == 60)
        #expect(report.state.wallet[.wood] == 15)
    }

    @Test("the earned and pulled amounts are logged, and a repeat sync adds nothing")
    func logsAndRepeats() async throws {
        let r = try rig(wallet: ResourceBundle(food: 100, wood: 60))
        r.fake.set(halfRingDay())
        _ = try await sync(r)
        let entries = try r.store.logEntries()
        #expect(!entries.contains { if case .earned(let id, _) = $0.change { return id == r.scaffoldID } else { return false } })
        #expect(entries.contains { if case .pulled(let id, _) = $0.change { return id == r.scaffoldID } else { return false } })
        let saved = try #require(try r.store.loadCity())
        #expect(saved.lastPullAt == t0)
        let again = try await sync(r)
        #expect(again.collected.isEmpty)
        #expect(again.collected.scaffoldGains.isEmpty)
        #expect(try r.store.loadCity()?.lastPullAt == t0)
    }

    @Test("the food walk is part of the replay: one interval per hour since tracking began")
    func foodInReplay() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        #expect(report.foodReport.intervals == 2)
        #expect(report.collected.foodEaten == report.foodReport.eaten)
        #expect(try r.store.loadCity()?.food == report.food)
    }

    @Test("instant mode sends every earned amount to the stockpile and pulls nothing")
    func instantMode() async throws {
        let r = try rig(wallet: ResourceBundle(food: 100, wood: 60))
        r.coordinator.mode = .instant
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        #expect(report.collected.scaffoldGains.isEmpty)
        #expect(report.state.wallet[.wood] == 75)
    }

    // MARK: today's rings

    @Test("today's rings hold move, exercise and stand fractions as of this sync, and are saved")
    func rings() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        let rings = try #require(report.todayRings)
        #expect(rings == TodayRings(day: today, move: Decimal(string: "0.5")!, exercise: Decimal(string: "0.5")!, stand: Decimal(string: "0.5")!, asOf: t0))
        #expect(try r.store.loadCity()?.todayRings == rings)
    }

    @Test("a goal of 0 gives a ring of 0, not a trap")
    func zeroGoalRing() {
        let readings = [SourceReading(source: .move, day: today, total: 50, goal: 0)]
        let rings = LiveSyncCoordinator.todayRings(readings, today: today, now: t0)
        #expect(rings?.move == 0)
        #expect(LiveSyncCoordinator.todayRings([], today: today, now: t0) == nil)
        #expect(LiveSyncCoordinator.todayRings([SourceReading(source: .move, day: yesterday, total: 1, goal: 1)], today: today, now: t0) == nil)
    }

    // MARK: overnight (R10)

    @Test("the first sync of a new day makes a report; a second the same day does not")
    func overnightFirstOfDay() async throws {
        let r = try rig(wallet: ResourceBundle(food: 100, wood: 60), lastSync: t0.addingTimeInterval(-7200), lastOpenedDay: yesterday)
        r.fake.set(halfRingDay())
        let first = try await sync(r)
        #expect(first.rolledOver)
        let report = try #require(first.overnight)
        #expect(report.scaffolds.first?.id == r.scaffoldID)
        #expect(report.scaffolds.first?.earned.isEmpty == true)
        #expect(report.dayPayouts.map(\.day) == [today])
        #expect(try r.store.loadCity()?.lastOpenedDay == today)
        let second = try await sync(r)
        #expect(!second.rolledOver)
        #expect(second.overnight == nil)
    }

    @Test("a sync that gained nothing is empty, even with food eaten or a daily max mark")
    func emptyCollected() {
        let quiet = CollectedPayload(gained: .zero, foodEaten: 3, capReached: [.food], sinceLast: 60)
        #expect(quiet.isEmpty)
        let dust = CollectedPayload(gained: ResourceBundle(wood: Decimal(string: "0.4")!), foodEaten: 0, capReached: [], sinceLast: 60)
        #expect(dust.isEmpty)
        let real = CollectedPayload(gained: ResourceBundle(wood: 2), foodEaten: 0, capReached: [], sinceLast: 60)
        #expect(!real.isEmpty)
    }

    @Test("the very first sync never rolls over")
    func firstSyncNoRoll() async throws {
        let r = try rig()
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        #expect(!report.rolledOver)
        #expect(report.overnight == nil)
    }

    @Test("a roll-over where nothing was gained gives no report")
    func overnightNothing() async throws {
        let r = try rig(wallet: ResourceBundle(food: 100), lastSync: t0.addingTimeInterval(-7200), lastOpenedDay: yesterday)
        var paid = PaidProgress()
        for source in [Source.move, .exercise, .stand, .steps] { paid.paid[PaidKey(source: source, day: today)] = Decimal(string: "0.5")! }
        try r.store.savePaid(paid)
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        #expect(report.rolledOver)
        #expect(report.overnight == nil)
    }

    @Test("after a 30 hour gap the report lists the gains and when the build became ready")
    func overnightLongGap() async throws {
        let gap: TimeInterval = 30 * 3600
        let r = try rig(
            cost: ResourceBundle(wood: 20), wallet: ResourceBundle(food: 5000, wood: 500),
            lastSync: t0.addingTimeInterval(-gap), lastOpenedDay: yesterday, trackedFor: gap + 3600)
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        let line = try #require(report.overnight?.scaffolds.first)
        // 20 wood at 30 an hour fills in 40 minutes, long before the earn 30 minutes ago.
        let readyAt = try #require(line.readyAt)
        #expect(abs(readyAt.timeIntervalSince(t0.addingTimeInterval(-gap)) - 40 * 60) < 1)
        #expect(line.pulled[.wood] == 20)
        #expect(report.readyIDs == [r.scaffoldID])
    }

    @Test("after a 3 day gap every scaffold's pull shows")
    func overnightThreeDays() async throws {
        let gap: TimeInterval = 72 * 3600
        let r = try rig(
            cost: ResourceBundle(wood: 3000), wallet: ResourceBundle(food: 99_999, wood: 5000),
            lastSync: t0.addingTimeInterval(-gap), lastOpenedDay: DayKey(year: 2026, month: 3, day: 12), trackedFor: gap)
        r.fake.set(halfRingDay())
        let report = try await sync(r)
        let line = try #require(report.overnight?.scaffolds.first)
        #expect(line.pulled[.wood] == 2160)       // 72 h x 30
    }
}

// MARK: - View model

@MainActor
@Suite("CityViewModel: stockpile")
struct StockpileViewModelTests {
    private func makeVM(clock: Clock = FixedClock(t0)) throws -> CityViewModel {
        let vm = CityViewModel(
            data: data, store: nil, router: Router(), clock: clock,
            defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        vm.openBuilding(try #require(vm.state.buildings.first).id)
        for type in ResourceType.allCases { vm.debugAdd(type, amount: 500) }
        vm.turnTipsOff()
        vm.router.dismiss()
        return vm
    }
    private func place(_ vm: CityViewModel, _ id: String, _ column: Int, _ row: Int) {
        vm.beginPlacement(id)
        vm.tapCell(GridPosition(column: column, row: row))
        vm.confirmPlacement()
        vm.router.dismiss()
    }

    @Test("a fourth open scaffold is refused with tooManyScaffolds")
    func cap() throws {
        let vm = try makeVM()
        place(vm, "house", -4, -4)
        place(vm, "house", -2, -4)
        place(vm, "house", 2, -4)
        #expect(vm.state.buildings.filter { $0.scaffold != nil }.count == 3)
        vm.beginPlacement("house")
        vm.tapCell(GridPosition(column: -4, row: 2))
        #expect(vm.preview?.error == .tooManyScaffolds)     // shown on the preview, so Confirm does nothing
        vm.confirmPlacement()
        #expect(vm.state.buildings.count == 4)       // hall plus three
    }

    @Test("no build menu entry is greyed out by cost: placing is free")
    func noGreyOut() throws {
        let vm = try makeVM()
        vm.debugReset()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        vm.openBuilding(try #require(vm.state.buildings.first).id)
        let wallet = vm.state.wallet                       // the Hall start: 30 wood, 100 gold
        // Three houses cost 15 wood and 50+ gold each: more than the wallet, yet all three place.
        place(vm, "house", -4, -4)
        place(vm, "house", -2, -4)
        place(vm, "house", 2, -4)
        #expect(vm.state.buildings.filter { $0.scaffold != nil }.count == 3)
        #expect(vm.state.wallet == wallet)
    }

    @Test("instant mode, from the debug setting, takes the cost and the building is open at once")
    func instant() throws {
        let vm = try makeVM()
        #expect(vm.constructionMode == .timed)
        vm.setInstantBuild(true)
        #expect(vm.constructionMode == .instant)
        let before = vm.state.wallet
        place(vm, "farm", -4, -4)
        let farm = try #require(vm.state.buildings.last)
        #expect(farm.status == .open)
        #expect(vm.state.wallet == before - ResourceBundle(wood: 24, gold: 30))
        vm.setInstantBuild(false)
        #expect(vm.constructionMode == .timed)
    }

    @Test("an intent settles the timeline first: a scaffold placed later is not paid for the past")
    func settlesFirst() throws {
        let clock = TickClock(t0)
        let vm = try makeVM(clock: clock)
        place(vm, "house", -4, -4)
        let first = try #require(vm.state.buildings.last)
        vm.addWorker(first.id)
        clock.advance(hours: 2)
        place(vm, "house", -2, -4)
        let second = try #require(vm.state.buildings.last)
        #expect(second.scaffold?.gathered == .zero)
        // 720 wood a day (30 an hour), one worker, 2 hours: up to 60, or the whole cost if smaller.
        // A House costs less than 60 wood, so it fills and opens on its own (R11); what it gathered is its `costPaid`.
        let cost = try #require(first.scaffold).cost[.wood]
        #expect(cost <= 60)
        #expect(vm.state.building(first.id)?.status == .open)
        #expect(vm.state.building(first.id)?.costPaid[.wood] == cost)
        #expect(vm.lastPullAt == clock.now)
        #expect(vm.recentCauses(for: first.id).first?.hasSuffix("from stock") == true)
    }

    // MARK: status and causes

    @Test("the status line: needs a worker, waiting on, an hour count, or nothing")
    func statusLine() throws {
        let vm = try makeVM()
        let none = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 15), workers: 0)
        #expect(vm.scaffoldStatus(none).line == "Needs a worker")
        let one = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 15, gold: 10), workers: 1)
        // The stockpile holds 500 of everything: 15 wood at 720 a day takes half an hour.
        #expect(vm.scaffoldStatus(one).line == "Under 1 h left at this pace")
        let model = ScaffoldStatusModel.make(one, stock: .zero, data: data)
        #expect(model.line == "Waiting on: Wood, Gold")
        let short = ScaffoldStatusModel.make(one, stock: ResourceBundle(wood: 5, gold: 50), data: data)
        #expect(short.line == nil)                     // enough to start, not enough to finish: no made-up number
        let ready = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 15), gathered: ResourceBundle(wood: 15), workers: 0, ready: true)
        #expect(ScaffoldStatusModel.make(ready, stock: .zero, data: data).line == nil)
    }

    @Test("the causes log shows the newest first and names the source")
    func causes() {
        let id = UUID()
        let entries = [
            TimedChange(time: t0, change: .earned(id: id, amount: ResourceBundle(wood: 25))),
            TimedChange(time: t0.addingTimeInterval(60), change: .pulled(id: id, amount: ResourceBundle(wood: 20))),
            TimedChange(time: t0.addingTimeInterval(90), change: .pulled(id: UUID(), amount: ResourceBundle(wood: 99))),
            TimedChange(time: t0.addingTimeInterval(120), change: .pulled(id: id, amount: ResourceBundle(wood: Decimal(string: "0.4")!))),
        ]
        #expect(CauseText.lines(entries, for: id, data: data) == ["20 Wood from stock", "+25 Wood from workouts"])
        #expect(CauseText.lines(entries, for: id, data: data, limit: 1) == ["20 Wood from stock"])
    }

    // MARK: collected view and rings

    @Test("the collected view splits earned amounts into scaffolds and stockpile")
    func collectedSplit() {
        let payload = CollectedPayload(
            gained: ResourceBundle(wood: 15), foodEaten: 0, capReached: [], sinceLast: nil,
            scaffoldGains: [ScaffoldGain(id: UUID(), earned: ResourceBundle(wood: 10), pulled: ResourceBundle(wood: 3))],
            toStockpile: ResourceBundle(wood: 5))
        let view = CollectedView.make(payload)
        #expect(view.toScaffolds.map(\.amount) == [10])
        #expect(view.toStock.map(\.amount) == [5])
        #expect(view.gained.map(\.amount) == [15])
    }

    private func ring(_ type: ResourceType, _ fraction: Decimal, day: DayKey = today, asOf: Date = t0) -> ResourceRingModel? {
        let rings = TodayRings(day: day, move: fraction, exercise: fraction, stand: fraction, asOf: asOf)
        return ResourceRingModel.make(type, rings: rings, today: today, now: t0, data: data)
    }

    @Test("rings: 40%, 100%, 130%, 150% and above")
    func ringLaps() throws {
        func laps(_ f: Decimal) throws -> (Double, Double, Bool) {
            let m = try #require(ring(.wood, f))
            return (m.lap1, m.lap2, m.dailyMax)
        }
        #expect(try laps(Decimal(string: "0.4")!) == (0.4, 0, false))
        #expect(try laps(1) == (1, 0, false))
        let (a, b, c) = try laps(Decimal(string: "1.3")!)
        #expect(a == 1 && abs(b - 0.6) < 1e-9 && !c)
        #expect(try laps(Decimal(string: "1.5")!) == (1, 1, true))
        #expect(try laps(3) == (1, 1, true))
    }

    @Test("rings: each resource reads its own ring, gold has none, a new day resets, old numbers are stale")
    func ringRules() throws {
        let rings = TodayRings(day: today, move: Decimal(string: "0.2")!, exercise: Decimal(string: "0.5")!, stand: 1, asOf: t0)
        func lap(_ t: ResourceType) -> Double? { ResourceRingModel.make(t, rings: rings, today: today, now: t0, data: data)?.lap1 }
        #expect(lap(.food) == 0.2 && lap(.wood) == 0.5 && lap(.stone) == 1)
        #expect(lap(.gold) == nil)
        let stale = ResourceRingModel.make(.food, rings: rings, today: today, now: t0.addingTimeInterval(4 * 3600), data: data)
        #expect(stale?.stale == true)
        #expect(ring(.food, Decimal(string: "0.5")!)?.stale == false)
        let newDay = ResourceRingModel.make(.food, rings: rings, today: DayKey(year: 2026, month: 3, day: 16), now: t0, data: data)
        #expect(newDay?.lap1 == 0 && newDay?.dailyMax == false && newDay?.stale == true)
        #expect(ResourceRingModel.make(.food, rings: nil, today: today, now: t0, data: data)?.lap1 == 0)
    }

    // MARK: slice f: overnight card, cap message

    /// A report with a real overnight section: a farm scaffold fed by stock and a workout.
    private func overnightReport(_ vm: CityViewModel) -> SyncReport {
        let farm = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: -4, row: -4), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 20), workers: 1))
        let start = CityState(wallet: ResourceBundle(wood: 100), buildings: [farm])
        let events = [EarnEvent(time: t0.addingTimeInterval(-3600), resource: .stone, amount: 5, day: today)]
        let from = t0.addingTimeInterval(-30 * 3600)
        let replay = ConstructionReplay.run(start, events: events, food: FoodState(lastFoodAt: from), from: from, to: t0, data: data)
        let overnight = OvernightReport.make(events: events, replay: replay)
        let result = SyncResult(events: events, paid: vm.paid, payout: ResourceBundle(stone: 5), capReached: [], at: t0)
        return SyncReport(
            state: vm.state, paid: vm.paid, food: replay.food, foodReport: replay.foodReport, result: result,
            log: vm.log, at: t0,
            collected: CollectedPayload(gained: ResourceBundle(stone: 5), foodEaten: 0, capReached: [], sinceLast: 60),
            rolledOver: true, overnight: overnight, lastOpenedDay: today)
    }

    @Test("a roll-over sync opens the daily summary with the overnight card instead of the collected modal")
    func overnightShows() throws {
        let vm = try makeVM()
        vm.handle(.synced(overnightReport(vm)))
        #expect(vm.router.current == .dailySummary)
        #expect(vm.collected == nil)
        #expect(vm.overnightView?.scaffolds.count == 1)
        vm.dismissOvernight()
        #expect(vm.overnightView == nil)
    }

    @Test("the overnight text names the building, the sources, the ready time and the day")
    func overnightText() throws {
        let vm = try makeVM()
        let report = try #require(overnightReport(vm).overnight)
        let text = OvernightView.make(report, data: data, calendar: utc)
        // 20 wood at 30 an hour is ready 40 minutes after the start, which is 06:00 the day before.
        #expect(text.scaffolds == ["Farm: 20 Wood from stock, ready at 06:40"])
        #expect(text.stockLine == "To the stockpile: 5 Stone")
        #expect(text.days == ["3/15: 5 Stone"])
        #expect(OvernightView.title == "While you were away")
    }

    @Test("a sync with no roll-over still shows the collected modal")
    func noRolloverModal() throws {
        let vm = try makeVM()
        let payload = CollectedPayload(gained: ResourceBundle(food: 10), foodEaten: 0, capReached: [], sinceLast: 60)
        let result = SyncResult(events: [], paid: vm.paid, payout: payload.gained, capReached: [], at: t0)
        vm.handle(.synced(SyncReport(
            state: vm.state, paid: vm.paid, food: FoodState(lastFoodAt: t0), foodReport: FoodReport(), result: result,
            log: vm.log, at: t0, collected: payload)))
        #expect(vm.router.current == .collected(payload))
    }

    @Test("the build menu says why when the scaffold cap is reached, and not in instant mode")
    func capFlag() throws {
        let vm = try makeVM()
        #expect(!vm.scaffoldCapReached)
        place(vm, "house", -4, -4)
        place(vm, "house", -2, -4)
        place(vm, "house", 2, -4)
        #expect(vm.scaffoldCapReached)
        vm.setInstantBuild(true)
        #expect(!vm.scaffoldCapReached)
        vm.setInstantBuild(false)
    }
}

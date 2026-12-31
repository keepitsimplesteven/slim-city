import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private let today = DayKey(year: 2026, month: 3, day: 15)
private let yesterday = DayKey(year: 2026, month: 3, day: 14)
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// Half of each ring today, earned half an hour before `t0`.
private func halfRingDay() -> HealthDay {
    let start = t0.addingTimeInterval(-3600)
    let end = start.addingTimeInterval(1800)
    return HealthDay(
        day: today, moveKilocalories: 250, moveGoalKilocalories: 500, exerciseMinutes: 15, exerciseGoalMinutes: 30,
        standHours: 6, standGoalHours: 12, steps: 5000,
        samples: [
            RawSample(source: .move, start: start, end: end, value: 250),
            RawSample(source: .exercise, start: start, end: end, value: 15),
            RawSample(source: .stand, start: start, end: end, value: 6),
            RawSample(source: .steps, start: start, end: end, value: 5000, userEntered: true),
        ])
}

private struct StubPartner: PartnerSource {
    var amount: Decimal
    func cities() -> [CityRule] { data.dock.cities }
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer {
        EarnedAnswer(amount: amount, isFinal: true)
    }
}

@MainActor
@Suite("Dock hook after LiveSyncCoordinator.apply (R7.14)")
struct DockSyncHookTests {
    private struct Rig {
        let store: PersistenceController
        let coordinator: LiveSyncCoordinator
        let dock: DockService
    }

    /// An open Hall and Dock, last synced two days ago on the day before yesterday.
    private func rig(dockBuilt: Bool = true) throws -> Rig {
        let store = try PersistenceController(inMemory: true)
        let fake = FakeHealthProvider(status: .authorized)
        fake.set(halfRingDay())
        let hall = PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
        let dockBuilding = PlacedBuilding(definitionID: "dock", anchor: GridPosition(column: 5, row: -1), status: .open)
        let buildings = dockBuilt ? [hall, dockBuilding] : [hall]
        let start = t0.addingTimeInterval(-3 * 86_400)
        let lastSync = t0.addingTimeInterval(-2 * 86_400)
        try store.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion, state: CityState(wallet: ResourceBundle(), buildings: buildings),
            trackingStartedAt: start, lastSyncAt: lastSync, lastPullAt: lastSync, lastOpenedDay: yesterday))
        for b in buildings { try store.appendLog(TimedChange(time: start, change: .placed(b))) }
        let coordinator = LiveSyncCoordinator(provider: fake, store: store, data: data, clock: FixedClock(t0), calendar: utc)
        let dock = DockService(store: store, data: data, partner: StubPartner(amount: 100), calendar: utc)
        coordinator.dock = dock
        return Rig(store: store, coordinator: coordinator, dock: dock)
    }

    /// Signs a 24 hour contract for stone at `signedAt` through the real path.
    private func sign(_ r: Rig, at signedAt: Date, offering: ResourceType = .wood) throws {
        _ = try r.dock.send(Offer(need: .stone, offer: offering, termIndex: 0), to: "ironhaven", at: signedAt)
        var scratch = CityState(wallet: ResourceBundle(), buildings: [
            PlacedBuilding(definitionID: "dock", anchor: GridPosition(column: 5, row: -1), status: .open)])
        r.dock.afterSync(events: [], now: signedAt.addingTimeInterval(6), state: &scratch)
    }

    private func sync(_ r: Rig) async throws -> SyncReport {
        guard case .synced(let report) = await r.coordinator.sync() else { throw SyncFailed() }
        return report
    }
    private struct SyncFailed: Error {}

    @Test("a contract that ended while the app was closed pays at the next sync and shows in the overnight report")
    func settlesAtSync() async throws {
        let r = try rig()
        try sign(r, at: t0.addingTimeInterval(-50 * 3600))              // ended 26 hours ago
        let report = try await sync(r)
        #expect(report.rolledOver)
        // The wallet holds what the sync put in the stockpile plus the 25 stone (25% of 100).
        #expect(report.state.wallet[.stone] == report.collected.toStockpile[.stone] + 25)
        #expect(try r.store.loadCity()?.state.wallet == report.state.wallet)
        let lines = try #require(report.overnight).contracts
        #expect(lines.map(\.receivedLine) == ["You received 25 stone from Ironhaven"])
        #expect(report.dockNotices.contains(.contractEnded(lines[0])))
        #expect(r.dock.record.contract == nil)
        #expect(r.dock.record.log == lines)
    }

    @Test("the sync's own events count toward a running contract")
    func recordsEvents() async throws {
        let r = try rig()
        try sign(r, at: t0.addingTimeInterval(-3 * 3600), offering: .wood)
        let report = try await sync(r)
        let contract = try #require(r.dock.record.contract)
        let inWindow = report.result.events.filter { $0.time >= contract.signedAt && $0.time <= contract.endsAt }
        #expect(!inWindow.isEmpty)
        for resource in ResourceType.allCases {
            let expected = inWindow.filter { $0.resource == resource }.reduce(Decimal(0)) { $0 + $1.amount }
            #expect((contract.sent[resource] ?? 0) == expected)
        }
        #expect(report.overnight?.contracts.isEmpty == true)
    }

    @Test("without a Dock in the city the contract waits and nothing is paid")
    func noDock() async throws {
        let r = try rig(dockBuilt: false)
        try sign(r, at: t0.addingTimeInterval(-50 * 3600))
        let report = try await sync(r)
        #expect(report.dockNotices.isEmpty)
        #expect(report.overnight?.contracts.isEmpty ?? true)
        #expect(report.state.wallet[.stone] == report.collected.toStockpile[.stone])
    }

    @Test("with no Dock service wired in a sync is unchanged")
    func notWired() async throws {
        let r = try rig()
        r.coordinator.dock = nil
        let report = try await sync(r)
        #expect(report.dockNotices.isEmpty)
        #expect(report.overnight?.contracts.isEmpty ?? true)
    }
}

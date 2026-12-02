import Foundation
import Testing
import SlimCityCore
@testable import SlimCityPersistence

@Suite("Stockpile storage (design 4)")
struct StockpileStorageTests {
    private func controller() throws -> PersistenceController { try PersistenceController(inMemory: true) }
    private func at(_ s: Double) -> Date { Sample.t0.addingTimeInterval(s) }

    static let rings = TodayRings(
        day: DayKey(year: 2026, month: 3, day: 15), move: Decimal(string: "0.4")!,
        exercise: Decimal(string: "1.25")!, stand: 1, asOf: Sample.t0.addingTimeInterval(90))

    private func full() -> CitySnapshot {
        var s = Sample.snapshot()
        s.lastPullAt = Sample.t0.addingTimeInterval(300)
        s.lastOpenedDay = DayKey(year: 2026, month: 3, day: 15)
        s.todayRings = Self.rings
        return s
    }

    @Test("the new fields map to the stored model and back")
    func mapping() throws {
        let stored = StoredCity()
        try stored.apply(full())
        #expect(try stored.snapshot() == full())
    }

    @Test("a snapshot without the new fields loads them as nil")
    func nils() throws {
        let stored = StoredCity()
        try stored.apply(Sample.snapshot())
        let back = try stored.snapshot()
        #expect(back.lastPullAt == nil)
        #expect(back.lastOpenedDay == nil)
        #expect(back.todayRings == nil)
    }

    @Test("the new fields survive a save and a load")
    func roundTrip() throws {
        let c = try controller()
        try c.saveCity(full())
        #expect(try c.loadCity() == full())
    }

    @Test("saving again with the fields cleared clears them")
    func clear() throws {
        let c = try controller()
        try c.saveCity(full())
        try c.saveCity(Sample.snapshot())
        #expect(try c.loadCity()?.todayRings == nil)
        #expect(try c.loadCity()?.lastPullAt == nil)
    }

    @Test("an old-version save is discarded, then a fresh city loads with nil new fields")
    func oldSaveWiped() throws {
        let c = try controller()
        var old = full()
        old.schemaVersion = 1
        try c.saveCity(old)
        try c.appendLog(TimedChange(time: at(1), change: .opened(id: UUID())))
        let current = try GameData.load().schemaVersion
        #expect(try c.wipeIfSchemaChanged(expected: current))
        #expect(try c.loadCity() == nil)
        #expect(try c.logEntries().isEmpty)
        let fresh = CitySnapshot(schemaVersion: current, state: CityState())
        try c.saveCity(fresh)
        let loaded = try #require(try c.loadCity())
        #expect(loaded == fresh)
        #expect(loaded.lastPullAt == nil && loaded.lastOpenedDay == nil && loaded.todayRings == nil)
        #expect(try !c.wipeIfSchemaChanged(expected: current))
    }

    @Test("a save at the current schema version is kept")
    func currentKept() throws {
        let c = try controller()
        let current = try GameData.load().schemaVersion
        var s = full()
        s.schemaVersion = current
        try c.saveCity(s)
        #expect(try !c.wipeIfSchemaChanged(expected: current))
        #expect(try c.loadCity() == s)
    }

    // MARK: 4.2 log storage

    @Test("a saved and reloaded log keeps .pulled and .earned with their amounts and kinds")
    func logPulledEarned() throws {
        let c = try controller()
        let id = UUID()
        let pulled = TimedChange(time: at(10), change: .pulled(id: id, amount: ResourceBundle(wood: Decimal(string: "7.125")!, gold: 2)))
        let earned = TimedChange(time: at(20), change: .earned(id: id, amount: ResourceBundle(stone: 3)))
        let ready = TimedChange(time: at(30), change: .ready(id: id))
        for entry in [pulled, earned, ready] { try c.append(entry) }
        #expect(try c.logEntries() == [pulled, earned, ready])
        #expect(try c.entries(since: .distantPast).map(\.change.kind) == ["pulled", "earned", "ready"])
        #expect(try c.logEntries(since: at(20)) == [earned, ready])
    }

    @Test("a log with the new cases replays to the same city after a reload")
    func logReplays() throws {
        let c = try controller()
        let farm = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .scaffold,
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 24), workers: 1))
        let entries = [
            TimedChange(time: at(1), change: .placed(farm)),
            TimedChange(time: at(2), change: .pulled(id: farm.id, amount: ResourceBundle(wood: 10))),
            TimedChange(time: at(3), change: .earned(id: farm.id, amount: ResourceBundle(wood: 14))),
            TimedChange(time: at(3), change: .ready(id: farm.id)),
        ]
        for e in entries { try c.append(e) }
        let log = try StateLog(store: c)
        #expect(log.latest == StateLog(baseline: CityState(), entries: entries).latest)
        #expect(log.latest.building(farm.id)?.status == .ready)
        #expect(log.state(at: at(2)).building(farm.id)?.scaffold?.gathered == ResourceBundle(wood: 10))
    }
}

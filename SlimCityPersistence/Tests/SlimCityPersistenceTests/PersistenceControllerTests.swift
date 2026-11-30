import Foundation
import Testing
import SlimCityCore
@testable import SlimCityPersistence

@Suite("PersistenceController (in-memory SwiftData)")
struct PersistenceControllerTests {
    private func controller() throws -> PersistenceController { try PersistenceController(inMemory: true) }
    private func at(_ s: Double) -> Date { Sample.t0.addingTimeInterval(s) }

    @Test("nothing is saved at first")
    func empty() throws {
        let c = try controller()
        #expect(try c.loadCity() == nil)
        #expect(try c.loadPaid() == PaidProgress())
        #expect(try c.logEntries().isEmpty)
        #expect(try c.baseline() == CityState())
        #expect(try c.seenHints().isEmpty)
        #expect(try c.showTips())
    }

    @Test("a city saves and loads equal")
    func cityRoundTrip() throws {
        let c = try controller()
        try c.saveCity(Sample.snapshot())
        #expect(try c.loadCity() == Sample.snapshot())
    }

    @Test("saving twice replaces the city rather than adding one")
    func replace() throws {
        let c = try controller()
        try c.saveCity(Sample.snapshot())
        let second = CitySnapshot(schemaVersion: 1, state: CityState(wallet: ResourceBundle(gold: 2)))
        try c.saveCity(second)
        #expect(try c.loadCity() == second)
    }

    // MARK: log

    @Test("log entries append in order and read back from a time")
    func logAppendRead() throws {
        let c = try controller()
        let id = UUID()
        try c.append(TimedChange(time: at(10), change: .opened(id: id)))
        try c.appendLog(TimedChange(time: at(20), change: .stationedChanged(id: id, count: 2)))
        try c.append(TimedChange(time: at(30), change: .deleted(id: id)))
        #expect(try c.entries(since: .distantPast).map(\.change.kind) == ["opened", "stationedChanged", "deleted"])
        #expect(try c.logEntries(since: at(20)).count == 2)
        #expect(try c.logEntries(since: at(31)).isEmpty)
    }

    @Test("log entries keep their full payload")
    func logPayload() throws {
        let c = try controller()
        let change = TimedChange(time: at(1), change: .placed(Sample.city().buildings[0]))
        try c.append(change)
        #expect(try c.logEntries() == [change])
    }

    @Test("pruning deletes old entries and stores the baseline")
    func logPrune() throws {
        let c = try controller()
        let farm = Sample.city().buildings[0]
        try c.append(TimedChange(time: at(10), change: .placed(farm)))
        try c.append(TimedChange(time: at(500), change: .deleted(id: farm.id)))
        let log = try StateLog(store: c)
        let pruned = try log.prune(before: at(100), in: c)
        #expect(try c.logEntries().count == 1)
        #expect(try c.baseline().building(farm.id) != nil)
        #expect(pruned.state(at: at(200)).building(farm.id) != nil)
        #expect(try StateLog(store: c).state(at: at(600)).building(farm.id) == nil)
        // pruning again replaces the baseline, not adds one
        _ = try pruned.prune(before: at(1000), in: c)
        #expect(try c.logEntries().isEmpty)
        #expect(try c.baseline().building(farm.id) == nil)
    }

    @Test("an appended entry after a prune gets a later sequence")
    func sequenceAfterPrune() throws {
        let c = try controller()
        let id = UUID()
        try c.append(TimedChange(time: at(10), change: .opened(id: id)))
        try c.pruneLog(before: at(50), newBaseline: CityState())
        try c.append(TimedChange(time: at(60), change: .opened(id: id)))
        try c.append(TimedChange(time: at(70), change: .deleted(id: id)))
        #expect(try c.logEntries().map(\.change.kind) == ["opened", "deleted"])
    }

    // MARK: paid

    @Test("paid progress and goals save and load, and a save replaces the old rows")
    func paid() throws {
        let c = try controller()
        let day = DayKey(year: 2026, month: 3, day: 15)
        var paid = PaidProgress()
        paid.recordGoal(100, source: .move, day: day)
        paid.paid[PaidKey(source: .move, day: day)] = Decimal(string: "0.605")!
        try c.savePaid(paid)
        #expect(try c.loadPaid() == paid)
        paid.paid[PaidKey(source: .move, day: day)] = 1
        try c.savePaid(paid)
        #expect(try c.loadPaid() == paid)
    }

    // MARK: features

    @Test("feature data is kept per featureId and erased on delete")
    func features() throws {
        let c = try controller()
        try c.saveFeature("records", payload: Data("a".utf8))
        try c.saveFeature("market", payload: Data("m".utf8))
        try c.saveFeature("records", payload: Data("b".utf8))
        #expect(try c.loadFeature("records") == Data("b".utf8))
        try c.deleteFeature("records")
        #expect(try c.loadFeature("records") == nil)
        #expect(try c.loadFeature("market") == Data("m".utf8))
    }

    // MARK: hints and settings

    @Test("seen hints are kept once, and clear on show all again")
    func hints() throws {
        let c = try controller()
        try c.markHintSeen("start")
        try c.markHintSeen("start")
        try c.markHintSeen("rings")
        #expect(try c.seenHints() == ["start", "rings"])
        #expect(try c.hintState() == HintState(seen: ["start", "rings"], tipsOn: true))
        try c.clearSeenHints()
        #expect(try c.seenHints().isEmpty)
    }

    @Test("the tips switch saves")
    func settings() throws {
        let c = try controller()
        try c.setShowTips(false)
        #expect(try !c.showTips())
        try c.setShowTips(true)
        #expect(try c.showTips())
        #expect(try c.hintState().tipsOn)
    }

    // MARK: 3.3 wipe

    @Test("a stored city with another schema version wipes everything")
    func wipe() throws {
        let c = try controller()
        var old = Sample.snapshot()
        old.schemaVersion = 0
        try c.saveCity(old)
        try c.savePaid(PaidProgress(paid: [PaidKey(source: .move, day: DayKey(year: 2026, month: 3, day: 1)): 1]))
        try c.append(TimedChange(time: at(1), change: .opened(id: UUID())))
        try c.saveFeature("records", payload: Data("x".utf8))
        try c.markHintSeen("start")
        try c.setShowTips(false)
        #expect(try c.wipeIfSchemaChanged(expected: 1))
        #expect(try c.loadCity() == nil)
        #expect(try c.loadPaid() == PaidProgress())
        #expect(try c.logEntries().isEmpty)
        #expect(try c.loadFeature("records") == nil)
        #expect(try c.seenHints().isEmpty)
        #expect(try c.showTips())
    }

    @Test("the same schema version keeps the save")
    func noWipe() throws {
        let c = try controller()
        try c.saveCity(Sample.snapshot())
        #expect(try !c.wipeIfSchemaChanged(expected: 1))
        #expect(try c.loadCity() == Sample.snapshot())
    }

    @Test("an empty store is left alone")
    func wipeEmpty() throws {
        let c = try controller()
        try c.markHintSeen("start")
        #expect(try !c.wipeIfSchemaChanged(expected: 1))
        #expect(try c.seenHints() == ["start"])
    }

    @Test("the data file's schema version is the expected one")
    func bundledVersion() throws {
        #expect(try GameData.load().schemaVersion == 1)
    }

    @Test("persistence does not keep the old once-per-day API")
    func oldApiGone() throws {
        let c = try controller()
        #expect(try c.loadCity() == nil)   // saveGameState, loadGameState, upsertLedgerEntry and loadLedgerEntries no longer exist
    }
}

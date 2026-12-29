import Foundation
import Testing
@testable import SlimCityCore

@Suite("StateLog")
struct StateLogTests {
    private func t(_ s: Double) -> Date { Date(timeIntervalSince1970: 1_000_000 + s) }
    private let farm = T.building("farm", status: .scaffold,
                                  scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 24)))

    @Test("state(at:) replays up to the time, inclusive")
    func replay() {
        var log = StateLog()
        log.append(.placed(farm), at: t(10))
        log.append(.opened(id: farm.id), at: t(20))
        #expect(log.state(at: t(5)).buildings.isEmpty)
        #expect(log.state(at: t(10)).building(farm.id)?.status == .scaffold)
        #expect(log.state(at: t(15)).building(farm.id)?.status == .scaffold)
        #expect(log.state(at: t(20)).building(farm.id)?.status == .open)
        #expect(log.latest.building(farm.id)?.status == .open)
    }

    @Test("price at the start time: a worker change after the start is not seen")
    func priceAtStart() {
        let open = T.building("farm", stationed: 0)
        var log = StateLog(baseline: CityState(buildings: [open]))
        log.append(.stationedChanged(id: open.id, count: 2), at: t(100))
        let before = EffectsEngine.total(.food, in: log.state(at: t(99)), catalog: T.catalog, layout: .empty)
        let after = EffectsEngine.total(.food, in: log.state(at: t(100)), catalog: T.catalog, layout: .empty)
        #expect(before == 10)
        #expect(after == Decimal(string: "12.1")!)
    }

    @Test("a later delete still counts for earlier times")
    func laterDelete() {
        let open = T.building("farm")
        var log = StateLog(baseline: CityState(buildings: [open]))
        log.append(.deleted(id: open.id), at: t(50))
        #expect(log.state(at: t(49)).building(open.id) != nil)
        #expect(log.state(at: t(50)).building(open.id) == nil)
    }

    @Test("an out-of-order append lands in time order; equal times keep order")
    func ordering() {
        var log = StateLog()
        log.append(.placed(farm), at: t(30))
        log.append(.opened(id: farm.id), at: t(30))
        log.append(.deleted(id: farm.id), at: t(60))
        log.append(.moved(id: farm.id, anchor: GridPosition(column: 1, row: 1)), at: t(40))
        #expect(log.entries.map(\.time) == [t(30), t(30), t(40), t(60)])
        #expect(log.state(at: t(45)).building(farm.id)?.anchor == GridPosition(column: 1, row: 1))
        #expect(log.state(at: t(45)).building(farm.id)?.status == .open)
    }

    @Test("prune folds old entries into the baseline and keeps later times right")
    func prune() {
        var log = StateLog()
        log.append(.placed(farm), at: t(10))
        log.append(.opened(id: farm.id), at: t(20))
        log.append(.stationedChanged(id: farm.id, count: 1), at: t(100))
        let pruned = log.pruned(before: t(50))
        #expect(pruned.entries.count == 1)
        #expect(pruned.baseline.building(farm.id)?.status == .open)
        for time in [t(60), t(100), t(200)] {
            #expect(pruned.state(at: time) == log.state(at: time))
        }
    }

    @Test("retention is 7 days from the data, as a cutoff before now")
    func retention() {
        let now = t(0)
        let cutoff = StateLog.cutoff(now: now, retentionDays: T.data.logRetentionDays)
        #expect(now.timeIntervalSince(cutoff) == 7 * 86_400)
    }

    @Test("the in-memory store appends, reads, prunes and feeds a log")
    func store() throws {
        let store = InMemoryStateLogStore()
        try store.append(TimedChange(time: t(10), change: .placed(farm)))
        try store.append(TimedChange(time: t(20), change: .opened(id: farm.id)))
        try store.append(TimedChange(time: t(300), change: .deleted(id: farm.id)))
        #expect(try store.entries(since: t(15)).count == 2)
        let log = try StateLog(store: store)
        #expect(log.entries.count == 3)
        let pruned = try log.prune(before: t(100), in: store)
        #expect(try store.entries(since: .distantPast).count == 1)
        #expect(try store.baseline().building(farm.id)?.status == .open)
        #expect(pruned.state(at: t(200)).building(farm.id)?.status == .open)
        #expect(try StateLog(store: store).state(at: t(400)).building(farm.id) == nil)
    }
}

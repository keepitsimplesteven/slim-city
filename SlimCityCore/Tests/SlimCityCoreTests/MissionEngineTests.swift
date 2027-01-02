import Foundation
import Testing
@testable import SlimCityCore

@Suite("Mission engine (R3)")
struct MissionEngineTests {
    private let rules = T.realData.missions
    private let day = DayKey(year: 2026, month: 3, day: 15)
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func slots(
        _ totals: MissionTotals = MissionTotals(), record: MissionRecord = MissionRecord(),
        day: DayKey? = nil, reflection: Bool = true, multiplier: Decimal = 1
    ) -> [MissionSlot] {
        MissionEngine.slots(
            day: day ?? self.day, totals: totals, record: record, reflectionAvailable: reflection,
            multiplier: { _ in multiplier }, rules: rules)
    }

    private func slot(_ kind: String, in list: [MissionSlot]) -> MissionSlot { list.first { $0.kind.id == kind }! }

    // MARK: roll (3.1)

    @Test("the roll gives three different kinds")
    func threeDifferent() {
        for d in 1...28 {
            let kinds = MissionEngine.roll(day: DayKey(year: 2026, month: 3, day: d), reflectionAvailable: true, rules: rules)
            #expect(kinds.count == 3)
            #expect(Set(kinds.map(\.id)).count == 3)
        }
    }

    @Test("the same day rolls the same, other days differ somewhere")
    func stableAndVaries() {
        let a = MissionEngine.roll(day: day, reflectionAvailable: true, rules: rules).map(\.id)
        #expect(a == MissionEngine.roll(day: day, reflectionAvailable: true, rules: rules).map(\.id))
        let others = (1...28).map {
            MissionEngine.roll(day: DayKey(year: 2026, month: 4, day: $0), reflectionAvailable: true, rules: rules).map(\.id)
        }
        #expect(Set(others).count > 1)
    }

    @Test("Reflection is excluded when unavailable and the roll is still three kinds")
    func noReflection() {
        for d in 1...28 {
            let kinds = MissionEngine.roll(day: DayKey(year: 2026, month: 3, day: d), reflectionAvailable: false, rules: rules)
            #expect(kinds.count == 3)
            #expect(!kinds.contains { $0.id == "reflection" })
        }
    }

    @Test("Reflection can appear when available")
    func reflectionAppears() {
        let seen = (1...28).contains {
            MissionEngine.roll(day: DayKey(year: 2026, month: 3, day: $0), reflectionAvailable: true, rules: rules)
                .contains { $0.id == "reflection" }
        }
        #expect(seen)
    }

    // MARK: slots, settle, collect (3.2)

    @Test("tiers follow the roll order and a fresh board is all active")
    func freshBoard() {
        let list = slots()
        #expect(list.map(\.tier) == [0, 1, 2])
        #expect(list.allSatisfy { $0.state == .active })
        #expect(list.map(\.kind.id) == MissionEngine.roll(day: day, reflectionAvailable: true, rules: rules).map(\.id))
    }

    @Test("reaching the target makes a card done")
    func reachesTarget() {
        let first = slots()[0]
        let metricTotals = totals(for: first.kind.metric, value: first.target)
        #expect(slots(metricTotals)[0].state == .done)
        #expect(slots(totals(for: first.kind.metric, value: first.target - 1))[0].state == .active)
    }

    @Test("done sticks after settle when progress falls")
    func doneSticks() {
        let first = slots()[0]
        let high = slots(totals(for: first.kind.metric, value: first.target))
        let record = MissionEngine.settle(MissionRecord(), day: day, slots: high)
        #expect(slots(MissionTotals(), record: record)[0].state == .done)
    }

    @Test("reward at multiplier 1 matches the R3.7 table, halves up")
    func rewardTable() {
        let expected: [String: [Int]] = [
            "patrol": [25, 63, 150], "courier": [8, 20, 48], "repairs": [3, 8, 18], "reflection": [25, 63, 150],
        ]
        for (id, amounts) in expected {
            for tier in 0..<3 {
                let rule = rules.kinds.first { $0.id == id }!
                let raw = rule.rewardBase * rules.tierMultipliers[tier]
                #expect(MissionEngine.roundHalfUp(raw) == amounts[tier], "\(id) tier \(tier)")
            }
        }
        // Through slots: whatever the roll, each card matches the table.
        for s in slots() { #expect(s.reward == expected[s.kind.id]![s.tier]) }
    }

    @Test("a multiplier of 2 doubles the reward")
    func multiplierDoubles() {
        let one = slots(), two = slots(multiplier: 2)
        for (a, b) in zip(one, two) { #expect(b.reward == a.reward * 2) }
    }

    @Test("collect pays once, then throws")
    func collectOnce() throws {
        let first = slots()[0]
        let done = slots(totals(for: first.kind.metric, value: first.target))
        let (record, resource, amount) = try MissionEngine.collect(kind: first.kind.id, day: day, record: MissionRecord(), slots: done)
        #expect(resource == first.resource)
        #expect(amount == first.reward)
        let after = slots(totals(for: first.kind.metric, value: first.target), record: record)
        #expect(after[0].state == .collected)
        #expect(throws: MissionError.alreadyCollected) {
            try MissionEngine.collect(kind: first.kind.id, day: day, record: record, slots: after)
        }
    }

    @Test("collect on an active card or an unknown kind throws")
    func collectGuards() {
        let list = slots()
        #expect(throws: MissionError.notDone) {
            try MissionEngine.collect(kind: list[0].kind.id, day: day, record: MissionRecord(), slots: list)
        }
        #expect(throws: MissionError.unknownMission) {
            try MissionEngine.collect(kind: "nope", day: day, record: MissionRecord(), slots: list)
        }
    }

    @Test("a new day starts fresh")
    func newDay() throws {
        let first = slots()[0]
        let done = slots(totals(for: first.kind.metric, value: first.target))
        let (record, _, _) = try MissionEngine.collect(kind: first.kind.id, day: day, record: MissionRecord(), slots: done)
        let next = DayKey(year: 2026, month: 3, day: 16)
        #expect(slots(MissionTotals(), record: record, day: next).allSatisfy { $0.state == .active })
    }

    // MARK: record (3.3)

    @Test("the record round-trips as JSON")
    func roundTrip() throws {
        var record = MissionRecord()
        record.set(MissionFlag(done: true, collected: true), kind: "patrol", day: day)
        let back = try JSONDecoder().decode(MissionRecord.self, from: JSONEncoder().encode(record))
        #expect(back == record)
    }

    @Test("pruning drops days older than the retention")
    func pruning() {
        var record = MissionRecord()
        let now = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
        for d in [1, 7, 8, 14, 15] {
            record.set(MissionFlag(done: true), kind: "patrol", day: DayKey(year: 2026, month: 3, day: d))
        }
        let kept = record.pruned(now: now, retentionDays: 7, calendar: utc)
        #expect(Set(kept.days.keys) == ["2026-03-08", "2026-03-14", "2026-03-15"])
    }

    @Test("board delete keeps only today's flags")
    func deleteKeepsToday() {
        var record = MissionRecord()
        record.set(MissionFlag(done: true, collected: true), kind: "patrol", day: day)
        record.set(MissionFlag(done: true), kind: "courier", day: DayKey(year: 2026, month: 3, day: 14))
        let kept = record.keepingOnly(day: day)
        #expect(Set(kept.days.keys) == ["2026-03-15"])
        #expect(kept.flag(kind: "patrol", day: day).collected)
        #expect(MissionRecord().keepingOnly(day: day) == MissionRecord())
    }

    private func totals(for metric: String, value: Decimal) -> MissionTotals {
        switch metric {
        case "steps": return MissionTotals(steps: value)
        case "runDistance": return MissionTotals(runMeters: value)
        case "strengthMinutes": return MissionTotals(strengthMinutes: value)
        default: return MissionTotals(mindfulMinutes: value)
        }
    }
}

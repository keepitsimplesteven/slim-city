import Foundation

/// One local day of Health totals, read live and never saved (R3.4).
public struct MissionTotals: Equatable, Sendable {
    public var steps: Decimal
    /// Meters, from running workouts only.
    public var runMeters: Decimal
    public var strengthMinutes: Decimal
    public var mindfulMinutes: Decimal

    public init(
        steps: Decimal = 0, runMeters: Decimal = 0, strengthMinutes: Decimal = 0, mindfulMinutes: Decimal = 0
    ) {
        self.steps = steps
        self.runMeters = runMeters
        self.strengthMinutes = strengthMinutes
        self.mindfulMinutes = mindfulMinutes
    }

    /// The total a kind's `metric` reads. An unknown metric reads 0.
    func value(metric: String) -> Decimal {
        switch metric {
        case "steps": return steps
        case "runDistance": return runMeters
        case "strengthMinutes": return strengthMinutes
        case "mindfulMinutes": return mindfulMinutes
        default: return 0
        }
    }
}

public enum MissionState: String, Codable, Equatable, Sendable {
    case active, done, collected
}

public enum MissionError: Error, Equatable, Sendable {
    case unknownMission
    case notDone
    case alreadyCollected
}

/// One of the day's three cards (R3.3, R3.6, R3.7).
public struct MissionSlot: Equatable, Sendable, Identifiable {
    /// 0 easy, 1 medium, 2 hard.
    public let tier: Int
    public let kind: MissionKindRule
    public let target: Decimal
    public let progress: Decimal
    public let state: MissionState
    public let resource: ResourceType
    /// Whole units, with the building multipliers applied.
    public let reward: Int

    public var id: String { kind.id }
}

/// Flags for one mission on one day. Nothing else is saved (R3.11).
public struct MissionFlag: Codable, Equatable, Sendable {
    public var done: Bool
    public var collected: Bool

    public init(done: Bool = false, collected: Bool = false) {
        self.done = done
        self.collected = collected
    }
}

/// The `missionBoard` feature record: per day and kind id, the done and collected flags.
public struct MissionRecord: Codable, Equatable, Sendable {
    /// `yyyy-MM-dd` -> kind id -> flags.
    public private(set) var days: [String: [String: MissionFlag]]

    public init(days: [String: [String: MissionFlag]] = [:]) { self.days = days }

    public func flag(kind: String, day: DayKey) -> MissionFlag {
        days[day.stamp]?[kind] ?? MissionFlag()
    }

    public mutating func set(_ flag: MissionFlag, kind: String, day: DayKey) {
        days[day.stamp, default: [:]][kind] = flag
    }

    /// Drops days older than `retentionDays` before `now` (R3.12).
    public func pruned(now: Date, retentionDays: Int, calendar: Calendar) -> MissionRecord {
        let cutoff = DayKey(date: StateLog.cutoff(now: now, retentionDays: retentionDays), calendar: calendar)
        return MissionRecord(days: days.filter { key, _ in
            guard let day = DayKey(stamp: key) else { return false }
            return day >= cutoff
        })
    }

    /// The record after the board is deleted: only `day`'s flags stay, so a rebuild
    /// the same day cannot collect again (R3.12).
    public func keepingOnly(day: DayKey) -> MissionRecord {
        guard let flags = days[day.stamp] else { return MissionRecord() }
        return MissionRecord(days: [day.stamp: flags])
    }
}

extension DayKey {
    /// `yyyy-MM-dd`: a stable text form for seeds and record keys.
    public var stamp: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public init?(stamp: String) {
        let parts = stamp.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}

public enum MissionEngine {
    /// Three different kinds, one per tier, easy first. A seeded shuffle of the kinds
    /// for the date, with Reflection removed first when it is not available (R3.2, R3.13).
    public static func roll(day: DayKey, reflectionAvailable: Bool, rules: MissionRules) -> [MissionKindRule] {
        let pool = rules.kinds.filter { reflectionAvailable || $0.metric != "mindfulMinutes" }
        var random = SeededRandom(seed: "missions|\(day.stamp)")
        return Array(random.shuffle(pool).prefix(3))
    }

    /// The three cards for `day`. `multiplier` gives a resource's
    /// `workerMultiplier x connectedMultiplier x otherMultiplier`, read at call time (R3.7).
    public static func slots(
        day: DayKey, totals: MissionTotals, record: MissionRecord, reflectionAvailable: Bool,
        multiplier: (ResourceType) -> Decimal, rules: MissionRules
    ) -> [MissionSlot] {
        roll(day: day, reflectionAvailable: reflectionAvailable, rules: rules).enumerated().compactMap { tier, kind in
            guard let resource = ResourceType(rawValue: kind.resource),
                  kind.targets.indices.contains(tier), rules.tierMultipliers.indices.contains(tier)
            else { return nil }
            let target = kind.targets[tier]
            let progress = totals.value(metric: kind.metric)
            let flag = record.flag(kind: kind.id, day: day)
            let state: MissionState = flag.collected ? .collected : (flag.done || progress >= target ? .done : .active)
            let raw = kind.rewardBase * rules.tierMultipliers[tier] * multiplier(resource)
            return MissionSlot(
                tier: tier, kind: kind, target: target, progress: progress, state: state,
                resource: resource, reward: roundHalfUp(raw))
        }
    }

    /// Writes `done` for every card that reached its target, so a later fall in Health
    /// data does not undo it (R3.6).
    public static func settle(_ record: MissionRecord, day: DayKey, slots: [MissionSlot]) -> MissionRecord {
        var result = record
        for slot in slots where slot.state == .done {
            var flag = result.flag(kind: slot.kind.id, day: day)
            if !flag.done {
                flag.done = true
                result.set(flag, kind: slot.kind.id, day: day)
            }
        }
        return result
    }

    /// Collects one `done` card once. Returns the new record and what to add to the wallet (R3.8).
    public static func collect(
        kind: String, day: DayKey, record: MissionRecord, slots: [MissionSlot]
    ) throws(MissionError) -> (record: MissionRecord, resource: ResourceType, amount: Int) {
        guard let slot = slots.first(where: { $0.kind.id == kind }) else { throw .unknownMission }
        switch slot.state {
        case .active: throw .notDone
        case .collected: throw .alreadyCollected
        case .done: break
        }
        var result = record
        result.set(MissionFlag(done: true, collected: true), kind: kind, day: day)
        return (result, slot.resource, slot.reward)
    }

    /// Whole numbers, halves up (62.5 is 63).
    static func roundHalfUp(_ value: Decimal) -> Int {
        var v = value
        var out = Decimal()
        NSDecimalRound(&out, &v, 0, .plain)
        return NSDecimalNumber(decimal: out).intValue
    }
}

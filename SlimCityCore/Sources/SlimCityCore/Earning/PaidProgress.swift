import Foundation

/// One source on one day: the unit paid progress is tracked in.
public struct PaidKey: Hashable, Codable, Sendable {
    public let source: Source
    public let day: DayKey
    public init(source: Source, day: DayKey) {
        self.source = source
        self.day = day
    }
}

/// What has been paid so far, and the goal fixed for each source and day.
///
/// Paid progress never goes down (R1.4). The first goal seen for a source and
/// day wins (R2.4, R2.5).
public struct PaidProgress: Equatable, Codable, Sendable {
    public var paid: [PaidKey: Decimal]
    public var goals: [PaidKey: Decimal]

    public init(paid: [PaidKey: Decimal] = [:], goals: [PaidKey: Decimal] = [:]) {
        self.paid = paid
        self.goals = goals
    }

    public func paidAmount(_ source: Source, _ day: DayKey) -> Decimal {
        paid[PaidKey(source: source, day: day)] ?? 0
    }

    /// Stores the goal if none is stored for that source and day, and returns
    /// the goal that counts.
    @discardableResult
    public mutating func recordGoal(_ goal: Decimal, source: Source, day: DayKey) -> Decimal {
        let key = PaidKey(source: source, day: day)
        if let existing = goals[key], existing > 0 { return existing }
        // A goal of 0 means Health had nothing yet (not asked, or the watch has not synced).
        // Never fix it for the day: the day would pay nothing and show empty rings for good.
        if goal > 0 { goals[key] = goal }
        return goal
    }
}

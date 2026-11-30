import Foundation
import SlimCityCore

/// Turns Health days into the Core engine's `SourceReading`s (D9, R27.4).
///
/// Pure mapping, so it is unit tested headlessly. Which resource reads which
/// source, and where each goal comes from, is in the data file
/// (`resources.<id>.source` and `.goal`). "Pay only the difference" is the Core
/// engine's rule (paid progress per source and day), not this adapter's.
public enum SyncInputAdapter {
    public static func readings(from days: [HealthDay], data: GameData) -> [SourceReading] {
        var result: [SourceReading] = []
        for day in days.sorted(by: { $0.day < $1.day }) {
            for type in ResourceType.allCases {
                guard let rule = data.rule(for: type) else { continue }
                let (total, healthGoal) = figures(day, rule.source)
                let goal: Decimal
                switch rule.goal {
                case .health: goal = healthGoal
                case .fixed(let fixed): goal = fixed
                }
                let samples = day.samples
                    .filter { $0.source == rule.source }
                    .map { SourceSample(start: $0.start, end: $0.end, value: $0.value, userEntered: $0.userEntered) }
                result.append(SourceReading(source: rule.source, day: day.day, total: total, goal: goal, samples: samples))
            }
        }
        return result
    }

    /// A source's day total and the goal Health reports for it (0 when unknown).
    private static func figures(_ day: HealthDay, _ source: Source) -> (total: Decimal, goal: Decimal) {
        switch source {
        case .move: return (day.moveKilocalories, day.moveGoalKilocalories)
        case .exercise: return (day.exerciseMinutes, day.exerciseGoalMinutes)
        case .stand: return (day.standHours, day.standGoalHours)
        case .steps: return (day.steps, 0)
        }
    }
}

/// "No data after the ask" means blocked (R17.1). Health does not report
/// "denied", so the only signal is empty results.
public enum HealthAccessCheck {
    /// Blocked when Health is unavailable or denied, or when every day returned
    /// nothing at all (no totals, no goals, no samples).
    public static func isBlocked(status: HealthAuthorizationStatus, days: [HealthDay]) -> Bool {
        if status == .denied { return true }
        if status == .notDetermined { return false }   // not asked yet: not blocked, just waiting
        return days.allSatisfy(\.isEmpty)
    }
}

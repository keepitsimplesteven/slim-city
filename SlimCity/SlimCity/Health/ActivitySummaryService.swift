import Foundation
import SlimCityCore
#if canImport(HealthKit)
import HealthKit

/// One day of Activity ring data, with the goals set for that day.
struct RingDay: Equatable, Sendable {
    let day: DayKey
    let moveKilocalories: Decimal
    let moveGoalKilocalories: Decimal
    let exerciseMinutes: Decimal
    let exerciseGoalMinutes: Decimal
    let standHours: Decimal
    let standGoalHours: Decimal
}

/// Reads HealthKit's activity summaries: the Move, Exercise and Stand rings and
/// their goals. The watch writes these to Health and they sync to the phone.
///
/// Not verified headless: HealthKit needs a device or a simulator with data.
final class ActivitySummaryService: @unchecked Sendable {
    private let store: HKHealthStore
    private let calendar: Calendar

    init(store: HKHealthStore, calendar: Calendar) {
        self.store = store
        self.calendar = calendar
    }

    func rings(from start: DayKey, to end: DayKey) async throws -> [RingDay] {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthDataError.unavailable }
        let cal = calendar
        func components(_ key: DayKey) -> DateComponents {
            var c = DateComponents()
            c.calendar = cal
            c.year = key.year
            c.month = key.month
            c.day = key.day
            return c
        }
        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: components(start), end: components(end))
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, results, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                let mapped = (results ?? []).compactMap { summary -> RingDay? in
                    var parts = summary.dateComponents(for: cal)
                    parts.calendar = cal
                    guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
                    func value(_ q: HKQuantity, _ unit: HKUnit) -> Decimal { Decimal(q.doubleValue(for: unit)) }
                    return RingDay(
                        day: DayKey(year: year, month: month, day: day),
                        moveKilocalories: value(summary.activeEnergyBurned, .kilocalorie()),
                        moveGoalKilocalories: value(summary.activeEnergyBurnedGoal, .kilocalorie()),
                        exerciseMinutes: value(summary.appleExerciseTime, .minute()),
                        exerciseGoalMinutes: value(summary.appleExerciseTimeGoal, .minute()),
                        standHours: value(summary.appleStandHours, .count()),
                        standGoalHours: value(summary.appleStandHoursGoal, .count()))
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
    }
}
#endif

import Foundation
import SlimCityCore
#if canImport(HealthKit)
import HealthKit

/// The Mission board's Health reads (town R4), on top of the rings' `HealthKitService`.
///
/// Per local day: steps (a statistics query, so Watch and phone are not counted twice),
/// running distance (from running workouts, through each workout's own statistics, never
/// `HKWorkout.totalDistance`), strength minutes (workout duration, by activity type) and
/// Mindful Minutes (end minus start of `mindfulSession` samples). Read-only.
///
/// A late-synced sample keeps its own times, so a re-read picks it up. Delivery follows
/// background delivery, so the numbers are as live as Health allows (R4.4).
///
/// NOT VERIFIED HEADLESS. This file was written without an Xcode build, a simulator or a
/// device. It needs a compile check, then a run against real Health data (a run, a
/// strength workout, a Breathe session). The authorization it needs (mindful minutes and
/// walking/running distance) is added to `HealthKitService.readTypes`.
public final class HealthKitMissionProvider: MissionHealthProviding, @unchecked Sendable {
    private let store: HKHealthStore
    private let calendar: Calendar
    private let strengthTypes: [HKWorkoutActivityType]
    /// Drop samples the user typed in (`typedInFilter` hook, town R3.5).
    private let skipTypedIn: Bool

    private let stepType = HKQuantityType(.stepCount)
    private let distanceType = HKQuantityType(.distanceWalkingRunning)
    private let mindfulType = HKCategoryType(.mindfulSession)

    /// - Parameters:
    ///   - strengthWorkoutTypes: the data list `missions.strengthWorkoutTypes`. A name this
    ///     file does not know is skipped.
    ///   - skipTypedIn: true when the `typedInFilter` hook is on.
    public init(
        store: HKHealthStore = HKHealthStore(), calendar: Calendar = .current,
        strengthWorkoutTypes: [String], skipTypedIn: Bool
    ) {
        self.store = store
        self.calendar = calendar
        self.strengthTypes = strengthWorkoutTypes.compactMap(Self.activityType)
        self.skipTypedIn = skipTypedIn
    }

    private static func activityType(_ name: String) -> HKWorkoutActivityType? {
        switch name {
        case "functionalStrengthTraining": return .functionalStrengthTraining
        case "traditionalStrengthTraining": return .traditionalStrengthTraining
        case "highIntensityIntervalTraining": return .highIntensityIntervalTraining
        case "coreTraining": return .coreTraining
        default: return nil
        }
    }

    // MARK: MissionHealthProviding

    public func missionTotals(for day: DayKey) async throws -> MissionTotals {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthDataError.unavailable }
        guard let start = day.startOfDay(in: calendar), let end = calendar.date(byAdding: .day, value: 1, to: start)
        else { throw HealthDataError.queryFailed("invalid day") }
        let dayPredicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        async let steps = stepTotal(dayPredicate)
        async let run = runMeters(dayPredicate)
        async let strength = strengthMinutes(dayPredicate)
        async let mindful = mindfulMinutes(dayPredicate)
        return try await MissionTotals(
            steps: steps, runMeters: run, strengthMinutes: strength, mindfulMinutes: mindful)
    }

    /// Any `mindfulSession` sample that ends on or after `since`.
    public func hasMindfulSamples(since: Date) async throws -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthDataError.unavailable }
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: .strictEndDate)
        let samples = try await samples(of: mindfulType, predicate: predicate, limit: 1)
        return !samples.isEmpty
    }

    // MARK: Queries

    /// Excludes typed-in objects when the switch is on. An object without the key counts as not typed in.
    private func withTypedInFilter(_ predicate: NSPredicate) -> NSPredicate {
        guard skipTypedIn else { return predicate }
        let typedIn = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyWasUserEntered, operatorType: .equalTo, value: true)
        return NSCompoundPredicate(andPredicateWithSubpredicates: [
            predicate, NSCompoundPredicate(notPredicateWithSubpredicate: typedIn),
        ])
    }

    private func stepTotal(_ day: NSPredicate) async throws -> Decimal {
        try await sum(stepType, predicate: withTypedInFilter(day), unit: .count())
    }

    /// Sum of `distanceWalkingRunning` inside each running workout of the day.
    private func runMeters(_ day: NSPredicate) async throws -> Decimal {
        let runs = HKQuery.predicateForWorkouts(with: .running)
        let workouts = try await samples(
            of: .workoutType(), predicate: withTypedInFilter(NSCompoundPredicate(andPredicateWithSubpredicates: [day, runs])))
        var total: Decimal = 0
        for workout in workouts.compactMap({ $0 as? HKWorkout }) {
            total += try await sum(
                distanceType, predicate: HKQuery.predicateForObjects(from: workout), unit: .meter())
        }
        return total
    }

    /// Workout duration in minutes, for the configured strength types.
    private func strengthMinutes(_ day: NSPredicate) async throws -> Decimal {
        guard !strengthTypes.isEmpty else { return 0 }
        let types = NSCompoundPredicate(orPredicateWithSubpredicates: strengthTypes.map {
            HKQuery.predicateForWorkouts(with: $0)
        })
        let workouts = try await samples(
            of: .workoutType(), predicate: withTypedInFilter(NSCompoundPredicate(andPredicateWithSubpredicates: [day, types])))
        let seconds = workouts.compactMap { $0 as? HKWorkout }.reduce(0.0) { $0 + $1.duration }
        return Decimal(seconds / 60)
    }

    /// End minus start of each mindful session, in minutes.
    private func mindfulMinutes(_ day: NSPredicate) async throws -> Decimal {
        let found = try await samples(of: mindfulType, predicate: withTypedInFilter(day))
        let seconds = found.reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }
        return Decimal(seconds / 60)
    }

    private func sum(_ type: HKQuantityType, predicate: NSPredicate, unit: HKUnit) async throws -> Decimal {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) {
                _, statistics, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                continuation.resume(returning: Decimal(statistics?.sumQuantity()?.doubleValue(for: unit) ?? 0))
            }
            store.execute(query)
        }
    }

    private func samples(
        of type: HKSampleType, predicate: NSPredicate, limit: Int = HKObjectQueryNoLimit
    ) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: limit, sortDescriptors: nil) {
                _, results, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                continuation.resume(returning: results ?? [])
            }
            store.execute(query)
        }
    }
}
#endif

import Foundation
import SlimCityCore
#if canImport(HealthKit)
import HealthKit

/// Live `HealthDataProviding` backed by HealthKit (R27).
///
/// Reads, all read-only:
/// - the Move, Exercise and Stand rings and their goals (activity summaries);
/// - active energy, exercise minutes, steps and stand hours as samples with
///   start and end times, each flagged when the user typed it in;
/// - the daily step total.
///
/// Background delivery is enabled hourly on the sample types. Health may deliver
/// less often, and background delivery for the activity summary itself is not
/// documented, so a wake re-reads everything.
///
/// NOT VERIFIED HEADLESS. HealthKit needs a device or a simulator with data, and
/// background wake needs a real phone with the
/// `com.apple.developer.healthkit.background-delivery` entitlement. The pure
/// mapping to the Core engine is `SyncInputAdapter`, which is unit tested.
public final class HealthKitService: HealthDataProviding, @unchecked Sendable {
    private let store: HKHealthStore
    private let calendar: Calendar
    private let rings: ActivitySummaryService

    private let stepType = HKQuantityType(.stepCount)
    private let energyType = HKQuantityType(.activeEnergyBurned)
    private let exerciseType = HKQuantityType(.appleExerciseTime)
    private let standType = HKCategoryType(.appleStandHour)
    private let mindfulType = HKCategoryType(.mindfulSession)
    private let runDistanceType = HKQuantityType(.distanceWalkingRunning)

    /// Includes Mindful Minutes and walking/running distance for the Mission board, so the
    /// first-run ask covers them (town R3.14). They are asked once, not later.
    private var readTypes: Set<HKObjectType> {
        [
            HKObjectType.activitySummaryType(), HKObjectType.workoutType(), stepType, energyType, exerciseType,
            standType, mindfulType, runDistanceType,
        ]
    }

    /// Sample types that can wake the app. The activity summary cannot.
    private var observedTypes: [HKSampleType] { [stepType, energyType, exerciseType, standType] }

    public init(store: HKHealthStore = HKHealthStore(), calendar: Calendar = .current) {
        self.store = store
        self.calendar = calendar
        self.rings = ActivitySummaryService(store: store, calendar: calendar)
    }

    public var isHealthDataAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// HealthKit never says whether read access was given. `.authorized` means
    /// the ask was already made. Whether data comes back decides "blocked" (R17).
    public func authorizationStatus() async -> HealthAuthorizationStatus {
        guard isHealthDataAvailable else { return .denied }
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: readTypes)
        return status == .unnecessary ? .authorized : .notDetermined
    }

    @discardableResult
    public func requestAuthorization() async throws -> HealthAuthorizationStatus {
        guard isHealthDataAvailable else { throw HealthDataError.unavailable }
        try await store.requestAuthorization(toShare: [], read: readTypes)
        return await authorizationStatus()
    }

    public func days(from start: DayKey, to end: DayKey) async throws -> [HealthDay] {
        guard isHealthDataAvailable else { throw HealthDataError.unavailable }
        guard let startDate = start.startOfDay(in: calendar),
              let endDay = end.startOfDay(in: calendar),
              let endDate = calendar.date(byAdding: .day, value: 1, to: endDay)
        else { throw HealthDataError.queryFailed("invalid day range") }

        let ringDays = try await rings.rings(from: start, to: end)
        let steps = try await dailySteps(from: startDate, to: endDate)
        var samples: [RawSample] = []
        samples += try await quantitySamples(energyType, .move, .kilocalorie(), startDate, endDate)
        samples += try await quantitySamples(exerciseType, .exercise, .minute(), startDate, endDate)
        samples += try await quantitySamples(stepType, .steps, .count(), startDate, endDate)
        samples += try await standSamples(startDate, endDate)

        var result: [HealthDay] = []
        var cursor = start
        while cursor <= end {
            var day = HealthDay(day: cursor)
            if let ring = ringDays.first(where: { $0.day == cursor }) {
                day.moveKilocalories = ring.moveKilocalories
                day.moveGoalKilocalories = ring.moveGoalKilocalories
                day.exerciseMinutes = ring.exerciseMinutes
                day.exerciseGoalMinutes = ring.exerciseGoalMinutes
                day.standHours = ring.standHours
                day.standGoalHours = ring.standGoalHours
            }
            day.steps = steps[cursor] ?? 0
            day.samples = samples.filter { DayKey(date: $0.start, calendar: calendar) == cursor }
            result.append(day)
            guard let next = cursor.startOfDay(in: calendar).flatMap({ calendar.date(byAdding: .day, value: 1, to: $0) })
            else { break }
            cursor = DayKey(date: next, calendar: calendar)
        }
        return result
    }

    /// Registers an observer and hourly background delivery for every sample
    /// type. One type failing does not stop the others. The wake is reported
    /// to Health as handled only after the sync finishes, so iOS keeps the app
    /// running long enough to finish it.
    public func startObserving(onWake: @escaping @Sendable () async -> Void) async throws {
        guard isHealthDataAvailable else { throw HealthDataError.unavailable }
        var firstError: Error?
        for type in observedTypes {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
                guard error == nil else { completion(); return }
                Task {
                    await onWake()
                    completion()
                }
            }
            store.execute(query)
            do { try await store.enableBackgroundDelivery(for: type, frequency: .hourly) } catch { firstError = firstError ?? error }
        }
        if let firstError { throw HealthDataError.queryFailed(firstError.localizedDescription) }
    }

    // MARK: - Queries

    private func dailySteps(from start: Date, to end: Date) async throws -> [DayKey: Decimal] {
        var interval = DateComponents()
        interval.day = 1
        let cal = calendar
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: stepType, quantitySamplePredicate: predicate, options: .cumulativeSum,
                anchorDate: cal.startOfDay(for: start), intervalComponents: interval)
            query.initialResultsHandler = { _, results, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                var out: [DayKey: Decimal] = [:]
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    let count = stat.sumQuantity()?.doubleValue(for: .count()) ?? 0
                    out[DayKey(date: stat.startDate, calendar: cal)] = Decimal(count)
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private func quantitySamples(
        _ type: HKQuantityType, _ source: Source, _ unit: HKUnit, _ start: Date, _ end: Date
    ) async throws -> [RawSample] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) {
                _, results, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                let mapped = (results as? [HKQuantitySample] ?? []).map { sample in
                    RawSample(
                        source: source, start: sample.startDate, end: sample.endDate,
                        value: Decimal(sample.quantity.doubleValue(for: unit)),
                        userEntered: (sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool) ?? false)
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
    }

    /// One sample per hour the user stood, worth 1 stand hour.
    private func standSamples(_ start: Date, _ end: Date) async throws -> [RawSample] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: standType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) {
                _, results, error in
                if let error {
                    continuation.resume(throwing: HealthDataError.queryFailed(error.localizedDescription))
                    return
                }
                let stood = (results as? [HKCategorySample] ?? []).filter {
                    $0.value == HKCategoryValueAppleStandHour.stood.rawValue
                }
                let mapped = stood.map {
                    RawSample(
                        source: .stand, start: $0.startDate, end: $0.endDate, value: 1,
                        userEntered: ($0.metadata?[HKMetadataKeyWasUserEntered] as? Bool) ?? false)
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
    }
}
#endif

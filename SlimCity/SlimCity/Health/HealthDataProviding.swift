import Foundation
import SlimCityCore

/// Authorization outcome for health data access, abstracted so the sync loop
/// and tests don't depend on `HKAuthorizationStatus`.
///
/// HealthKit does not say whether READ access was granted or denied. `.authorized`
/// here means "the ask was made". Whether data really arrives is decided by
/// `HealthAccessCheck` (R17).
public enum HealthAuthorizationStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

/// One Health sample, tagged with the source it feeds.
public struct RawSample: Equatable, Sendable {
    public let source: Source
    public let start: Date
    public let end: Date
    /// In the source's own unit (kcal, minutes, hours, steps).
    public let value: Decimal
    /// `HKMetadataKeyWasUserEntered` was set (R3.9).
    public let userEntered: Bool

    public init(source: Source, start: Date, end: Date, value: Decimal, userEntered: Bool = false) {
        self.source = source
        self.start = start
        self.end = end
        self.value = value
        self.userEntered = userEntered
    }
}

/// Everything Health says about one local day: the ring totals, the ring goals
/// set for that day, the day's step total, and the samples behind them.
public struct HealthDay: Equatable, Sendable {
    public let day: DayKey
    public var moveKilocalories: Decimal
    public var moveGoalKilocalories: Decimal
    public var exerciseMinutes: Decimal
    public var exerciseGoalMinutes: Decimal
    public var standHours: Decimal
    public var standGoalHours: Decimal
    public var steps: Decimal
    public var samples: [RawSample]

    public init(
        day: DayKey, moveKilocalories: Decimal = 0, moveGoalKilocalories: Decimal = 0,
        exerciseMinutes: Decimal = 0, exerciseGoalMinutes: Decimal = 0,
        standHours: Decimal = 0, standGoalHours: Decimal = 0,
        steps: Decimal = 0, samples: [RawSample] = []
    ) {
        self.day = day
        self.moveKilocalories = moveKilocalories
        self.moveGoalKilocalories = moveGoalKilocalories
        self.exerciseMinutes = exerciseMinutes
        self.exerciseGoalMinutes = exerciseGoalMinutes
        self.standHours = standHours
        self.standGoalHours = standGoalHours
        self.steps = steps
        self.samples = samples
    }

    /// True when Health returned nothing at all for the day (no totals, no goals,
    /// no samples).
    public var isEmpty: Bool {
        moveKilocalories == 0 && moveGoalKilocalories == 0 && exerciseMinutes == 0 && exerciseGoalMinutes == 0
            && standHours == 0 && standGoalHours == 0 && steps == 0 && samples.isEmpty
    }
}

/// The capability surface the live sync needs from a health source. The live
/// `HealthKitService` and a test fake are interchangeable.
public protocol HealthDataProviding: Sendable {
    /// Whether this device can provide health data at all.
    var isHealthDataAvailable: Bool { get }

    func authorizationStatus() async -> HealthAuthorizationStatus

    /// Asks for read access to the activity summary, workouts, active energy,
    /// exercise minutes, stand hours and steps (R16.2).
    @discardableResult
    func requestAuthorization() async throws -> HealthAuthorizationStatus

    /// One `HealthDay` per local day in `[start, end]`, oldest first. A day with
    /// no data is still returned (empty).
    func days(from start: DayKey, to end: DayKey) async throws -> [HealthDay]

    /// Starts passive background delivery. `onWake` runs when Health reports new
    /// samples, so the app can sync (R27.2). Health is told the wake is handled
    /// only after `onWake` returns, so the sync gets its background time.
    /// A no-op where unsupported.
    func startObserving(onWake: @escaping @Sendable () async -> Void) async throws
}

/// Errors surfaced by a health provider.
public enum HealthDataError: Error, Equatable, Sendable {
    case unavailable
    case authorizationDenied
    case queryFailed(String)
}

/// The extra Health reads the Mission board needs (town R4). Kept apart from
/// `HealthDataProviding` so the ring sync does not change.
public protocol MissionHealthProviding: Sendable {
    /// Steps, running distance, strength minutes and Mindful Minutes for one local day.
    func missionTotals(for day: DayKey) async throws -> MissionTotals
    /// True if any mindfulSession sample ends on or after `since`.
    func hasMindfulSamples(since: Date) async throws -> Bool
}

/// Fallback for platforms without HealthKit: reports unavailable, no data.
public struct UnavailableHealthProvider: HealthDataProviding, MissionHealthProviding {
    public init() {}
    public var isHealthDataAvailable: Bool { false }
    public func authorizationStatus() async -> HealthAuthorizationStatus { .denied }
    public func requestAuthorization() async throws -> HealthAuthorizationStatus { .denied }
    public func days(from start: DayKey, to end: DayKey) async throws -> [HealthDay] { [] }
    public func startObserving(onWake: @escaping @Sendable () async -> Void) async throws {}
    public func missionTotals(for day: DayKey) async throws -> MissionTotals { MissionTotals() }
    public func hasMindfulSamples(since: Date) async throws -> Bool { false }
}

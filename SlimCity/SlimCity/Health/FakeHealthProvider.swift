import Foundation
import SlimCityCore

/// A health source you can fill by hand. Used by the unit tests, and by DEBUG
/// builds as the fake feed (R17.4, R29). It fakes progress for a day, not whole
/// days, and it never writes paid progress: the normal sync pays from it.
public final class FakeHealthProvider: HealthDataProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [DayKey: HealthDay] = [:]
    private var status: HealthAuthorizationStatus
    private var wake: (@Sendable () async -> Void)?
    private let available: Bool

    public init(status: HealthAuthorizationStatus = .authorized, available: Bool = true) {
        self.status = status
        self.available = available
    }

    public var isHealthDataAvailable: Bool { available }

    public func authorizationStatus() async -> HealthAuthorizationStatus { lock.withLock { status } }

    public func requestAuthorization() async throws -> HealthAuthorizationStatus {
        lock.withLock {
            if status == .notDetermined { status = .authorized }
            return status
        }
    }

    public func days(from start: DayKey, to end: DayKey) async throws -> [HealthDay] {
        lock.withLock {
            stored.values.filter { $0.day >= start && $0.day <= end }.sorted { $0.day < $1.day }
        }
    }

    public func startObserving(onWake: @escaping @Sendable () async -> Void) async throws {
        lock.withLock { wake = onWake }
    }

    // MARK: Feeding it

    public func setStatus(_ new: HealthAuthorizationStatus) { lock.withLock { status = new } }

    /// Replaces a whole day.
    public func set(_ day: HealthDay) { lock.withLock { stored[day.day] = day } }

    /// Edits one day in place, creating it empty first.
    public func update(_ day: DayKey, _ edit: (inout HealthDay) -> Void) {
        lock.withLock {
            var value = stored[day] ?? HealthDay(day: day)
            edit(&value)
            stored[day] = value
        }
    }

    /// Adds progress for one day: a fraction of each ring's goal, set to fixed
    /// goals so the fake does not depend on a device. 0.5 = half a ring.
    public func addRingProgress(_ fraction: Decimal, on day: DayKey, at time: Date) {
        update(day) { d in
            if d.moveGoalKilocalories == 0 { d.moveGoalKilocalories = 500 }
            if d.exerciseGoalMinutes == 0 { d.exerciseGoalMinutes = 30 }
            if d.standGoalHours == 0 { d.standGoalHours = 12 }
            let move = d.moveGoalKilocalories * fraction
            let exercise = d.exerciseGoalMinutes * fraction
            let stand = d.standGoalHours * fraction
            let steps = 10_000 * fraction
            d.moveKilocalories += move
            d.exerciseMinutes += exercise
            d.standHours += stand
            d.steps += steps
            let end = time.addingTimeInterval(600)
            d.samples += [
                RawSample(source: .move, start: time, end: end, value: move),
                RawSample(source: .exercise, start: time, end: end, value: exercise),
                RawSample(source: .stand, start: time, end: end, value: stand),
                RawSample(source: .steps, start: time, end: end, value: steps),
            ]
        }
    }

    public func clear() { lock.withLock { stored = [:] } }

    /// Calls the observer, as a background-delivery wake would.
    public func triggerWake() async {
        let callback = lock.withLock { wake }
        await callback?()
    }
}

/// Mission Health reads you fill by hand, for tests and DEBUG builds.
public final class FakeMissionHealth: MissionHealthProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var days: [DayKey: MissionTotals] = [:]
    private var mindful = true
    private var failing = false

    public init() {}

    public func missionTotals(for day: DayKey) async throws -> MissionTotals {
        try lock.withLock {
            if failing { throw HealthDataError.queryFailed("fake") }
            return days[day] ?? MissionTotals()
        }
    }

    public func hasMindfulSamples(since: Date) async throws -> Bool {
        try lock.withLock {
            if failing { throw HealthDataError.queryFailed("fake") }
            return mindful
        }
    }

    public func set(_ totals: MissionTotals, on day: DayKey) { lock.withLock { days[day] = totals } }
    public func setHasMindful(_ value: Bool) { lock.withLock { mindful = value } }
    /// Makes every read throw, as a failed query does.
    public func setFailing(_ value: Bool) { lock.withLock { failing = value } }
}

import Foundation
import SlimCityCore
import SlimCityPersistence

/// What the player sees after a sync (R19). Built from a `SyncResult` and the
/// food walk.
public struct CollectedPayload: Equatable, Sendable {
    public let gained: ResourceBundle
    public let foodEaten: Decimal
    /// Resources whose daily cap is reached, for the "Daily max" mark.
    public let capReached: Set<ResourceType>
    /// Seconds since the last sync, nil on the first.
    public let sinceLast: TimeInterval?

    /// A sync with nothing new shows nothing (R19.4).
    public var isEmpty: Bool { gained.isEmpty && foodEaten == 0 }
}

/// Everything one finished sync produced.
public struct SyncReport: Equatable, Sendable {
    public let state: CityState
    public let paid: PaidProgress
    public let food: FoodState
    public let foodReport: FoodReport
    public let result: SyncResult
    public let log: StateLog
    public let at: Date
    public let collected: CollectedPayload
}

public enum SyncOutcome: Equatable, Sendable {
    /// No city saved yet (first run): nothing to sync.
    case noCity
    /// Health returned nothing after the ask (R17).
    case blocked
    /// Health could not be read.
    case failed(String)
    case synced(SyncReport)
}

/// Runs one live sync: read Health, build a `SyncInput`, run the Core engine,
/// walk the food intervals, and save (D9). Replaces the once-per-day claim.
///
/// It runs on the main actor so the code after the Health read has no
/// suspension point: nothing else can change the city between the load and the
/// save.
@MainActor
public final class LiveSyncCoordinator {
    private let provider: any HealthDataProviding
    private let store: PersistenceController
    private let data: GameData
    private let clock: Clock
    private let calendar: Calendar

    public init(
        provider: any HealthDataProviding, store: PersistenceController, data: GameData,
        clock: Clock = SystemClock(), calendar: Calendar = .current
    ) {
        self.provider = provider
        self.store = store
        self.data = data
        self.clock = clock
        self.calendar = calendar
    }

    /// Runs on open, on foreground and on a background-delivery wake (D9).
    public func sync() async -> SyncOutcome {
        guard (try? store.loadCity()) != nil else { return .noCity }

        let now = clock.now
        let window = Days.window(now: now, count: data.earning.catchUpDays, calendar: calendar)
        let status = await provider.authorizationStatus()
        let days: [HealthDay]
        do {
            days = try await provider.days(from: window[0], to: window[window.count - 1])
        } catch {
            return .failed(String(describing: error))
        }
        if HealthAccessCheck.isBlocked(status: status, days: days) { return .blocked }

        do { return .synced(try apply(days: days, now: clock.now)) } catch { return .failed(String(describing: error)) }
    }

    /// The part after the Health read. Public for tests.
    public func apply(days: [HealthDay], now: Date) throws -> SyncReport {
        guard var city = try store.loadCity() else { throw HealthDataError.queryFailed("no saved city") }
        let paid = try store.loadPaid()
        let log = try StateLog(store: store)

        let readings = SyncInputAdapter.readings(from: days, data: data)
        // A first sync pays only the retroactive window from the onboarding script (R16.5).
        let retro: Int? = city.lastSyncAt == nil
            ? OnboardingState(script: data.onboarding).startStep?.retroactiveDays ?? 1
            : nil
        let prepared = Days.prepare(
            readings, now: now, calendar: calendar, paid: paid, data: data, retroactiveDays: retro)
        let input = SyncInput(
            readings: prepared.readings, now: now, lastSyncAt: city.lastSyncAt ?? city.trackingStartedAt)
        let result = EarningEngine.apply(input, state: city.state, paid: prepared.paid, log: log, data: data)

        let foodStart = city.food ?? FoodState(lastFoodAt: city.trackingStartedAt ?? now)
        let eaten = FoodService.consume(to: now, state: result.state, food: foodStart, data: data)

        // Log the ready changes, then save city, paid progress and trim the log.
        for change in result.changes { try store.appendLog(TimedChange(time: now, change: change)) }
        let sinceLast = city.lastSyncAt.map { now.timeIntervalSince($0) }
        city.state = eaten.state
        city.lastSyncAt = now
        city.food = eaten.food
        try store.saveCity(city)
        try store.savePaid(result.paid)
        let fullLog = try StateLog(store: store)
        let cutoff = StateLog.cutoff(now: now, retentionDays: data.logRetentionDays)
        let kept = try fullLog.prune(before: cutoff, in: store)

        return SyncReport(
            state: eaten.state, paid: result.paid, food: eaten.food, foodReport: eaten.report, result: result,
            log: kept, at: now,
            collected: CollectedPayload(
                gained: result.payout, foodEaten: eaten.report.eaten, capReached: result.capReached,
                sinceLast: sinceLast))
    }
}

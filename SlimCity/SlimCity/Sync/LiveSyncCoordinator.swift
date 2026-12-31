import Foundation
import SlimCityCore
import SlimCityPersistence

/// Per-scaffold gains in one sync: what came from workouts and what from stock (R7).
public struct ScaffoldGain: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let earned: ResourceBundle
    public let pulled: ResourceBundle
    public var total: ResourceBundle { earned + pulled }

    public init(id: UUID, earned: ResourceBundle, pulled: ResourceBundle) {
        self.id = id
        self.earned = earned
        self.pulled = pulled
    }
}

/// What the player sees after a sync (R19). Built from a `SyncResult` and the
/// construction replay.
public struct CollectedPayload: Equatable, Sendable {
    /// What this sync earned from the rings (before it was split onto scaffolds).
    public let gained: ResourceBundle
    public let foodEaten: Decimal
    /// Resources whose daily cap is reached, for the "Daily max" mark.
    public let capReached: Set<ResourceType>
    /// Seconds since the last sync, nil on the first.
    public let sinceLast: TimeInterval?
    /// Per scaffold, earned and pulled this sync.
    public let scaffoldGains: [ScaffoldGain]
    /// Earned resources that could not go to a scaffold and went to the stockpile.
    public let toStockpile: ResourceBundle

    public init(
        gained: ResourceBundle, foodEaten: Decimal, capReached: Set<ResourceType>, sinceLast: TimeInterval?,
        scaffoldGains: [ScaffoldGain] = [], toStockpile: ResourceBundle = .zero
    ) {
        self.gained = gained
        self.foodEaten = foodEaten
        self.capReached = capReached
        self.sinceLast = sinceLast
        self.scaffoldGains = scaffoldGains
        self.toStockpile = toStockpile
    }

    /// A sync that collected nothing the player can see shows nothing (R19.4). Food eaten
    /// and daily-max marks only ride along with a real gain; amounts under 1 read as 0.
    public var isEmpty: Bool { ResourceType.allCases.allSatisfy { gained.display($0) == 0 } }
}

/// Everything one finished sync produced.
public struct SyncReport: Equatable, Sendable {
    public let state: CityState
    public let paid: PaidProgress
    public let food: FoodState
    public let foodReport: FoodReport
    public let result: SyncResult
    /// Buildings that became ready during this sync's replay.
    public let readyIDs: [UUID]
    public let log: StateLog
    public let at: Date
    public let collected: CollectedPayload
    /// The first sync of a new local day (R10). Never on the very first sync.
    public let rolledOver: Bool
    /// "While you were away": set only on a roll-over that gained something.
    public let overnight: OvernightReport?
    /// Today's ring fractions after this sync, nil when Health sent no data for today.
    public let todayRings: TodayRings?
    /// Where this sync's replay ended; the next one starts here.
    public let lastPullAt: Date
    public let lastOpenedDay: DayKey
    /// End time of the newest Health sample this read returned, nil when it returned none.
    /// This is how fresh Health's data is; `at` is only when the phone asked.
    public let newestSampleAt: Date?
    /// What the Dock wants the player told: a city offer, a contract that ended or is pending (R11).
    public let dockNotices: [DockNotice]

    public init(
        state: CityState, paid: PaidProgress, food: FoodState, foodReport: FoodReport, result: SyncResult,
        readyIDs: [UUID] = [], log: StateLog, at: Date, collected: CollectedPayload, rolledOver: Bool = false,
        overnight: OvernightReport? = nil, todayRings: TodayRings? = nil, lastPullAt: Date? = nil,
        lastOpenedDay: DayKey? = nil, newestSampleAt: Date? = nil, dockNotices: [DockNotice] = []
    ) {
        self.dockNotices = dockNotices
        self.newestSampleAt = newestSampleAt
        self.state = state
        self.paid = paid
        self.food = food
        self.foodReport = foodReport
        self.result = result
        self.readyIDs = readyIDs
        self.log = log
        self.at = at
        self.collected = collected
        self.rolledOver = rolledOver
        self.overnight = overnight
        self.todayRings = todayRings
        self.lastPullAt = lastPullAt ?? at
        self.lastOpenedDay = lastOpenedDay ?? DayKey(date: at, calendar: .current)
    }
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

/// Runs one live sync: read Health, turn it into earn events, replay the
/// construction timeline (earn, pull and food on one clock), log, and save
/// (design section 5). Replaces the once-per-day claim.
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
    /// `.instant` is the debug build mode (R9). The app sets it from its debug setting.
    public var mode: ConstructionMode = .timed
    /// Runs after the replay with this sync's events: contracts record, settle and pay into the
    /// wallet before the city is saved (R7.14). Nil until the Dock is wired in.
    public var dock: DockService?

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
            readings: prepared.readings, now: now, lastSyncAt: city.lastSyncAt ?? city.trackingStartedAt,
            calendar: calendar)
        let result = EarningEngine.apply(input, paid: prepared.paid, log: log, data: data)

        // Earn, pull and food share one timeline from the last replay to now (R7).
        let from = min(city.lastPullAt ?? city.lastSyncAt ?? city.trackingStartedAt ?? now, now)
        let foodStart = city.food ?? FoodState(lastFoodAt: city.trackingStartedAt ?? now)
        let replay = ConstructionReplay.run(
            city.state, events: result.events, food: foodStart, from: from, to: now, data: data, mode: mode)

        // The Dock sees the replayed city and may pay a settled contract into its wallet (R7.9).
        var replayedState = replay.state
        let docked = dock?.afterSync(events: result.events, now: now, state: &replayedState) ?? DockSyncResult()

        let today = DayKey(date: now, calendar: calendar)
        let rolledOver = city.lastSyncAt != nil && city.lastOpenedDay != today
        let overnight = rolledOver
            ? OvernightReport.make(events: result.events, replay: replay, contracts: docked.settled) : nil
        let rings = Self.todayRings(prepared.readings, today: today, now: now) ?? city.todayRings.flatMap { $0.day == today ? $0 : nil }

        // Log the replay's changes at their own times, then save city, paid progress and trim the log.
        for change in replay.changes { try store.appendLog(change) }
        let sinceLast = city.lastSyncAt.map { now.timeIntervalSince($0) }
        city.state = replayedState
        city.lastSyncAt = now
        city.food = replay.food
        city.lastPullAt = replay.lastPullAt
        city.lastOpenedDay = today
        city.todayRings = rings
        try store.saveCity(city)
        try store.savePaid(result.paid)
        let fullLog = try StateLog(store: store)
        let cutoff = StateLog.cutoff(now: now, retentionDays: data.logRetentionDays)
        let kept = try fullLog.prune(before: cutoff, in: store)

        var earned: [UUID: ResourceBundle] = [:]
        var pulled: [UUID: ResourceBundle] = [:]
        var readyIDs: [UUID] = []
        for timed in replay.changes {
            switch timed.change {
            case .earned(let id, let amount): earned[id] = (earned[id] ?? .zero) + amount
            case .pulled(let id, let amount): pulled[id] = (pulled[id] ?? .zero) + amount
            case .ready(let id): readyIDs.append(id)
            default: break
            }
        }
        let gains = replayedState.buildings.compactMap { b -> ScaffoldGain? in
            guard earned[b.id] != nil || pulled[b.id] != nil else { return nil }
            return ScaffoldGain(id: b.id, earned: earned[b.id] ?? .zero, pulled: pulled[b.id] ?? .zero)
        }

        return SyncReport(
            state: replayedState, paid: result.paid, food: replay.food, foodReport: replay.foodReport, result: result,
            readyIDs: readyIDs, log: kept, at: now,
            collected: CollectedPayload(
                gained: result.payout, foodEaten: replay.foodReport.eaten, capReached: result.capReached,
                sinceLast: sinceLast, scaffoldGains: gains, toStockpile: replay.earnedToStock),
            rolledOver: rolledOver, overnight: overnight, todayRings: rings, lastPullAt: replay.lastPullAt,
            lastOpenedDay: today, newestSampleAt: days.flatMap(\.samples).map(\.end).max(),
            dockNotices: docked.notices)
    }

    /// Today's move, exercise and stand fractions (total / goal) from the readings
    /// the engine pays on (R11). Nil when Health sent nothing for today.
    static func todayRings(_ readings: [SourceReading], today: DayKey, now: Date) -> TodayRings? {
        let mine = readings.filter { $0.day == today }
        guard !mine.isEmpty else { return nil }
        func fraction(_ source: Source) -> Decimal {
            guard let r = mine.first(where: { $0.source == source }), r.goal > 0 else { return 0 }
            return r.total / r.goal
        }
        return TodayRings(day: today, move: fraction(.move), exercise: fraction(.exercise), stand: fraction(.stand), asOf: now)
    }
}

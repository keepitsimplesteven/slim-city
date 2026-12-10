import Foundation
import SlimCityCore

// The watch relay still speaks in raw daily totals. SlimCityCore no longer has
// these types (the once-per-day ledger is gone), so the watch keeps its own
// copy. They are not used by the new live-sync game logic.

/// Raw daily HealthKit totals as the watch reports them.
public struct HealthMetrics: Equatable, Codable, Sendable, Hashable {
    public var stepCount: Int
    public var activeEnergyKilocalories: Double
    public var exerciseMinutes: Double

    public init(stepCount: Int = 0, activeEnergyKilocalories: Double = 0, exerciseMinutes: Double = 0) {
        self.stepCount = max(0, stepCount)
        self.activeEnergyKilocalories = max(0, activeEnergyKilocalories)
        self.exerciseMinutes = max(0, exerciseMinutes)
    }

    public static let zero = HealthMetrics()
}

/// One day of watch-reported metrics.
public struct DailyLedgerEntry: Equatable, Codable, Sendable, Hashable {
    public let day: DayKey
    public var metrics: HealthMetrics
    public var isClaimed: Bool
    public var containsUserEnteredData: Bool

    public init(day: DayKey, metrics: HealthMetrics = .zero, isClaimed: Bool = false, containsUserEnteredData: Bool = false) {
        self.day = day
        self.metrics = metrics
        self.isClaimed = isClaimed
        self.containsUserEnteredData = containsUserEnteredData
    }
}

/// What the phone-side watch receiver needs to merge a watch day. Nothing in
/// the new live sync implements this, so `PhoneConnectivityManager` is unused.
public protocol LedgerStore: Sendable {
    func loadLedgerEntries() throws -> [DailyLedgerEntry]
    func upsertLedgerEntry(_ entry: DailyLedgerEntry) throws
}

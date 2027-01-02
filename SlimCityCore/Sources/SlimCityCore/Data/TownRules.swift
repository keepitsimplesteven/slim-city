import Foundation

/// One mission kind: what it measures, what it pays, and the three tier targets (R3.3).
public struct MissionKindRule: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// A resource id: the reward resource.
    public let resource: String
    /// `steps`, `runDistance` (meters), `strengthMinutes` or `mindfulMinutes`.
    public let metric: String
    public let rewardBase: Decimal
    /// Easy, medium, hard.
    public let targets: [Decimal]
}

/// The `missions` block (R3, R10.6).
public struct MissionRules: Equatable, Codable, Sendable {
    public let tierMultipliers: [Decimal]
    public let reflectionLookbackDays: Int
    public let strengthWorkoutTypes: [String]
    public let kinds: [MissionKindRule]

    static let empty = MissionRules(
        tierMultipliers: [], reflectionLookbackDays: 0, strengthWorkoutTypes: [], kinds: [])
}

/// The `marketplace` block (R2.3).
public struct MarketplaceRules: Equatable, Codable, Sendable {
    /// Gold ring bases that buy one ring base of another resource.
    public let exchangeRate: Decimal
    public let payWith: String
    public let sells: [String]

    static let empty = MarketplaceRules(exchangeRate: 0, payWith: "", sells: [])
}

/// A contract length and the share of the city's earnings you receive (R7.3).
public struct TermRule: Equatable, Codable, Sendable {
    public let hours: Int
    public let share: Decimal
}

/// A simulated trade partner (R6.1). `profile` is how full each ring is on a normal day.
public struct CityRule: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let icon: String
    public let tag: String
    public let multiplier: Decimal
    public let profile: [String: Decimal]
}

public struct OffersPerDay: Equatable, Codable, Sendable {
    public let min: Int
    public let max: Int
}

public struct ActiveHours: Equatable, Codable, Sendable {
    public let from: Int
    public let to: Int
}

/// The `dock` block (R6, R7, R8, R10.6).
public struct DockRules: Equatable, Codable, Sendable {
    public let negotiationSlots: Int
    public let replyDelaySeconds: Int
    public let offersPerDay: OffersPerDay
    public let offerExpiryHours: Int
    public let activeHours: ActiveHours
    public let wobble: Decimal
    /// Resource ids that can be traded. Gold is not one of them (R7.2).
    public let tradable: [String]
    public let terms: [TermRule]
    public let cities: [CityRule]

    static let empty = DockRules(
        negotiationSlots: 0, replyDelaySeconds: 0, offersPerDay: OffersPerDay(min: 0, max: 0),
        offerExpiryHours: 0, activeHours: ActiveHours(from: 0, to: 0), wobble: 0,
        tradable: [], terms: [], cities: [])
}

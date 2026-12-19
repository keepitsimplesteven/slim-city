import Foundation
import SwiftData
import SlimCityCore

// MARK: - SwiftData models (CloudKit-shaped)
//
// CLOUDKIT COMPATIBILITY RULES (followed here so enabling sync later is a flip,
// not a rewrite):
//   1. Every stored property has a default value or is optional.
//   2. No `@Attribute(.unique)`. CloudKit has no unique constraints.
//   3. Relationships are optional (and get an inverse).
// Sync is OFF in the MVP; see `PersistenceController` for the single place it
// flips on. These classes hold NO game rules. They convert to and from the pure
// snapshot types in `CitySnapshot.swift`, which own the mapping.
//
// shortcut: small nested values (cost paid, upgrades owned, scaffold, log
// payloads) are stored as JSON `Data`, not as columns. Promote a field to a
// column only if a query needs it.

@Model
public final class StoredCity {
    public var schemaVersion: Int = 0
    public var walletFood: Decimal = 0
    public var walletWood: Decimal = 0
    public var walletStone: Decimal = 0
    public var walletGold: Decimal = 0
    public var trackingStartedAt: Date?
    public var lastSyncAt: Date?
    public var lastFoodAt: Date?
    public var graceStartedAt: Date?
    /// Where the last construction replay stopped.
    public var lastPullAt: Date?
    /// `DayKey` of the last open, as JSON, or nil.
    public var lastOpenedDayJSON: Data?
    /// `TodayRings` as JSON, or nil.
    public var todayRingsJSON: Data?

    @Relationship(deleteRule: .cascade, inverse: \StoredBuilding.city)
    public var buildings: [StoredBuilding]? = []

    public init() {}
}

@Model
public final class StoredBuilding {
    public var buildingID: UUID = UUID()
    /// Position in the city's building list, so load keeps the saved order.
    public var order: Int = 0
    public var definitionID: String = ""
    public var anchorColumn: Int = 0
    public var anchorRow: Int = 0
    public var rotation: Int = 0
    public var status: String = BuildingStatus.open.rawValue
    public var stationed: Int = 0
    public var upgradesOwnedJSON: Data = Data()
    public var costPaidJSON: Data = Data()
    /// The scaffold (target, cost, gathered, workers, ready flag) as JSON, or nil.
    public var scaffoldJSON: Data?
    public var city: StoredCity?

    public init() {}
}

@Model
public final class StoredPaidProgress {
    public var source: String = ""
    public var year: Int = 0
    public var month: Int = 0
    public var day: Int = 0
    public var paid: Decimal?
    public var goal: Decimal?

    public init() {}
}

@Model
public final class StoredLogEntry {
    public var sequence: Int = 0
    public var time: Date = Date(timeIntervalSince1970: 0)
    public var kind: String = ""
    public var payload: Data = Data()

    public init() {}
}

@Model
public final class StoredLogBaseline {
    public var payload: Data = Data()

    public init() {}
}

@Model
public final class StoredFeatureData {
    public var featureId: String = ""
    public var payload: Data = Data()

    public init() {}
}

@Model
public final class StoredSeenHint {
    public var hintID: String = ""

    public init() {}
}

@Model
public final class StoredSettings {
    public var showTips: Bool = true

    public init() {}
}

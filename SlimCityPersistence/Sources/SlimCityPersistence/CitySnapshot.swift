import Foundation
import SlimCityCore

/// A plain, `Codable` copy of what is saved for the city, and the mapping to and
/// from the SwiftData models.
///
/// WHY A SNAPSHOT LAYER: the `@Model` classes are CloudKit-shaped and carry
/// framework machinery. The pure Core types cannot import SwiftData. The
/// snapshot sits between them, and the mapping lives here so it can be unit
/// tested.
public struct CitySnapshot: Equatable, Codable, Sendable {
    /// The data file's `schemaVersion` when this was saved (R16.9).
    public var schemaVersion: Int
    public var state: CityState
    public var trackingStartedAt: Date?
    public var lastSyncAt: Date?
    public var food: FoodState?

    public init(
        schemaVersion: Int, state: CityState, trackingStartedAt: Date? = nil,
        lastSyncAt: Date? = nil, food: FoodState? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.state = state
        self.trackingStartedAt = trackingStartedAt
        self.lastSyncAt = lastSyncAt
        self.food = food
    }
}

enum Coding {
    static func encode<T: Encodable>(_ value: T) throws -> Data { try JSONEncoder().encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}

extension StoredCity {
    func apply(_ s: CitySnapshot) throws {
        schemaVersion = s.schemaVersion
        walletFood = s.state.wallet[.food]
        walletWood = s.state.wallet[.wood]
        walletStone = s.state.wallet[.stone]
        walletGold = s.state.wallet[.gold]
        trackingStartedAt = s.trackingStartedAt
        lastSyncAt = s.lastSyncAt
        lastFoodAt = s.food?.lastFoodAt
        graceStartedAt = s.food?.graceStartedAt
        buildings = try s.state.buildings.enumerated().map { index, b in
            let row = StoredBuilding()
            try row.apply(b, order: index)
            return row
        }
    }

    func snapshot() throws -> CitySnapshot {
        let rows = (buildings ?? []).sorted { $0.order < $1.order }
        return CitySnapshot(
            schemaVersion: schemaVersion,
            state: CityState(
                wallet: ResourceBundle(food: walletFood, wood: walletWood, stone: walletStone, gold: walletGold),
                buildings: try rows.map { try $0.placed() }),
            trackingStartedAt: trackingStartedAt,
            lastSyncAt: lastSyncAt,
            food: lastFoodAt.map { FoodState(lastFoodAt: $0, graceStartedAt: graceStartedAt) })
    }
}

extension StoredBuilding {
    func apply(_ b: PlacedBuilding, order: Int) throws {
        buildingID = b.id
        self.order = order
        definitionID = b.definitionID
        anchorColumn = b.anchor.column
        anchorRow = b.anchor.row
        rotation = b.rotation
        status = b.status.rawValue
        stationed = b.stationed
        upgradesOwnedJSON = try Coding.encode(b.upgradesOwned)
        costPaidJSON = try Coding.encode(b.costPaid)
        scaffoldJSON = try b.scaffold.map { try Coding.encode($0) }
    }

    func placed() throws -> PlacedBuilding {
        PlacedBuilding(
            id: buildingID, definitionID: definitionID,
            anchor: GridPosition(column: anchorColumn, row: anchorRow), rotation: rotation,
            status: BuildingStatus(rawValue: status) ?? .open,
            upgradesOwned: try Coding.decode([String].self, upgradesOwnedJSON),
            costPaid: try Coding.decode(ResourceBundle.self, costPaidJSON),
            scaffold: try scaffoldJSON.map { try Coding.decode(Scaffold.self, $0) },
            stationed: stationed)
    }
}

/// Paid progress as one row per source and day.
extension PaidProgress {
    struct Row: Equatable {
        var key: PaidKey
        var paid: Decimal?
        var goal: Decimal?
    }

    var rows: [Row] {
        Set(paid.keys).union(goals.keys).map { Row(key: $0, paid: paid[$0], goal: goals[$0]) }
    }

    init(rows: [Row]) {
        self.init()
        for row in rows {
            if let p = row.paid { paid[row.key] = p }
            if let g = row.goal { goals[row.key] = g }
        }
    }
}

extension StoredPaidProgress {
    func apply(_ row: PaidProgress.Row) {
        source = row.key.source.rawValue
        year = row.key.day.year
        month = row.key.day.month
        day = row.key.day.day
        paid = row.paid
        goal = row.goal
    }

    func row() -> PaidProgress.Row? {
        guard let src = Source(rawValue: source) else { return nil }
        return PaidProgress.Row(
            key: PaidKey(source: src, day: DayKey(year: year, month: month, day: day)), paid: paid, goal: goal)
    }
}

extension StateChange {
    /// A short name for the case, stored beside the JSON payload.
    var kind: String {
        switch self {
        case .placed: "placed"
        case .upgradeStarted: "upgradeStarted"
        case .ready: "ready"
        case .opened: "opened"
        case .moved: "moved"
        case .rotated: "rotated"
        case .deleted: "deleted"
        case .cancelled: "cancelled"
        case .stationedChanged: "stationedChanged"
        case .workersChanged: "workersChanged"
        case .pulled: "pulled"
        case .earned: "earned"
        }
    }
}

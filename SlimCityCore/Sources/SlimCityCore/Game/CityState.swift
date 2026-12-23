import Foundation

public enum BuildingStatus: String, Codable, Sendable, Hashable {
    case scaffold, ready, open
}

/// A build or an upgrade in progress on a building (D3).
public struct Scaffold: Equatable, Codable, Sendable, Hashable {
    public enum Target: Equatable, Codable, Sendable, Hashable {
        case newBuilding
        case upgrade(String)
    }

    public var target: Target
    /// Fixed at placement. Nothing is paid up front.
    public var cost: ResourceBundle
    /// Per cost resource, from 0 up to the cost: pulled plus earned.
    public var gathered: ResourceBundle
    public var workers: Int
    /// All bars are full and the "!" shows. Only the upgrade case reads this
    /// (a new building turns `status` to `.ready` instead).
    public var ready: Bool

    public init(
        target: Target, cost: ResourceBundle, gathered: ResourceBundle = .zero,
        workers: Int = 0, ready: Bool = false
    ) {
        self.target = target
        self.cost = cost
        self.gathered = gathered
        self.workers = workers
        self.ready = ready
    }
}

/// One copy of a building in the city.
public struct PlacedBuilding: Equatable, Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    public let definitionID: String
    /// The corner cell with the lowest column and row, after rotation.
    public var anchor: GridPosition
    /// Quarter turns, 0 to 3.
    public var rotation: Int
    public var status: BuildingStatus
    public var upgradesOwned: [String]
    /// Total paid for this copy and its open upgrades, for the refund.
    public var costPaid: ResourceBundle
    public var scaffold: Scaffold?
    /// Production people stationed here.
    public var stationed: Int

    public init(
        id: UUID = UUID(), definitionID: String, anchor: GridPosition, rotation: Int = 0,
        status: BuildingStatus, upgradesOwned: [String] = [], costPaid: ResourceBundle = .zero,
        scaffold: Scaffold? = nil, stationed: Int = 0
    ) {
        self.id = id
        self.definitionID = definitionID
        self.anchor = anchor
        self.rotation = rotation
        self.status = status
        self.upgradesOwned = upgradesOwned
        self.costPaid = costPaid
        self.scaffold = scaffold
        self.stationed = stationed
    }
}

/// What is built, and the wallet. The single source of truth for structure (D3).
///
/// Structure changes only through `apply(_:)`. Wallet changes are made by the
/// action that causes the change, and are not in the log.
public struct CityState: Equatable, Codable, Sendable {
    public var wallet: ResourceBundle
    public var buildings: [PlacedBuilding]

    public init(wallet: ResourceBundle = .zero, buildings: [PlacedBuilding] = []) {
        self.wallet = wallet
        self.buildings = buildings
    }

    public func building(_ id: UUID) -> PlacedBuilding? {
        buildings.first { $0.id == id }
    }

    /// 0 with no Hall. Otherwise 1 plus the Hall's opened upgrades.
    public var hallLevel: Int {
        guard let hall = buildings.first(where: { $0.definitionID == GameData.hallID }) else { return 0 }
        return 1 + hall.upgradesOwned.count
    }
}

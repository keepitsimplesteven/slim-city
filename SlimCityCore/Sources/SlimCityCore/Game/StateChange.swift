import Foundation

/// One structural change to the city. `CityState.apply` is the only place that
/// turns one into a new state, for live play and for log replay alike (D3).
public enum StateChange: Equatable, Codable, Sendable {
    case placed(PlacedBuilding)
    /// Starts an upgrade. `cost` becomes the scaffold's cost.
    case upgradeStarted(id: UUID, node: String, cost: ResourceBundle)
    /// All bars full: workers go free; a new building turns `ready`, an upgrade
    /// gets its scaffold `ready` flag.
    case ready(id: UUID)
    /// The "!" tap: a new building turns `open`, an upgrade's node is added.
    case opened(id: UUID)
    case moved(id: UUID, anchor: GridPosition)
    case rotated(id: UUID, rotation: Int, anchor: GridPosition)
    case deleted(id: UUID)
    /// Drops a scaffold: a new building goes, an upgrade scaffold clears.
    case cancelled(id: UUID)
    case stationedChanged(id: UUID, count: Int)
    case workersChanged(id: UUID, count: Int)
    /// Workers moved these amounts from the stockpile onto the scaffold (R6).
    /// Adds to `gathered`, clamped to the cost. The wallet is not touched here.
    case pulled(id: UUID, amount: ResourceBundle)
    /// Earned resources went onto the scaffold (R3). Same effect as `.pulled`.
    case earned(id: UUID, amount: ResourceBundle)
}

/// A change with the time it happened.
public struct TimedChange: Equatable, Codable, Sendable {
    public let time: Date
    public let change: StateChange

    public init(time: Date, change: StateChange) {
        self.time = time
        self.change = change
    }
}

/// The reason a build action could not be completed.
///
/// Returned (via `PlacementError`) so the UI layer can show specific feedback
/// without re-deriving the cause. The domain core owns all these rules; the
/// view only reacts.
public enum PlacementError: Error, Equatable, Sendable {
    /// The target cell is outside the grid bounds.
    case outOfBounds
    /// The target cell already has a building.
    case tileOccupied
    /// The wallet can't cover the building's cost.
    case insufficientResources
    /// The building id isn't in the catalog.
    case unknownBuilding
}

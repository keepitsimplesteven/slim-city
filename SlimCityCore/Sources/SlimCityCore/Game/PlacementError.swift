/// Why a build, upgrade or edit action was refused.
///
/// The domain core owns every rule. The UI only reacts to the case.
public enum PlacementError: Error, Equatable, Sendable {
    case unknownBuilding
    case unknownUpgrade
    /// The building id is not in the city.
    case notFound
    /// Locked until this Hall level.
    case locked(level: Int)
    /// Instant mode only: the stockpile cannot pay the cost.
    case notEnoughResources
    /// `construction.maxOpenScaffolds` scaffolds are already open.
    case tooManyScaffolds
    case outOfBounds
    case overlap
    /// A footprint cell is on terrain the building may not stand on (R2).
    case terrain
    /// Only one Village Hall.
    case hallLimit
    /// The building's `maxPerCity` is already reached (R1.4).
    case limitReached
    /// An upgrade needs these building ids open first.
    case needsBuildings([String])
    case upgradeInProgress
    /// The upgrade's own `needs` or `blocks` rule forbids it.
    case upgradeUnavailable
    /// No upgrade left (the top Hall level).
    case noNextUpgrade
    case hallNotDeletable
    /// The action does not fit the building's status.
    case wrongStatus
    case noWorkersFree
    /// At the worker limit of this scaffold or building.
    case workerLimit
}

import Foundation

/// A named failure when the data file is loaded and checked (R5.6, R30).
///
/// Each case says which kind of reference or rule broke and carries the bad id,
/// so a data edit that goes wrong tells the owner what to fix.
public enum GameDataError: Error, Equatable, Sendable {
    case malformed(String)
    case unknownResource(String)
    case missingResource(String)
    case unknownBuilding(String)
    case duplicateBuilding(String)
    case unknownUpgrade(building: String, id: String)
    case unknownEffect(building: String, id: String)
    case unknownEffectTarget(building: String, target: String)
    case unknownStagePart(building: String, part: String)
    case wrongStageCount(building: String, count: Int)
    /// A stage lists more parts than `art.partsLimit` (R25.6).
    case tooManyStageParts(building: String, stage: Int, count: Int, limit: Int)
    case invalidFootprint(building: String)
    case unknownBadge(String)
    case unknownHintTrigger(hint: String, trigger: String)
    case unknownHallStart(String)
    case unlockLevelOutOfRange(building: String, level: Int)
    case missingHall
    case hallLevelMissingNode(level: Int)
    case missingHook(String)
    /// `construction.maxOpenScaffolds` is below 1.
    case invalidMaxOpenScaffolds(Int)
    /// `construction.scaffoldBaseWeight` is below 0.
    case invalidScaffoldBaseWeight(Decimal)
    /// A resource has no `construction.pullPerDay` entry, or the entry is not above 0.
    case invalidPullPerDay(resource: String)
    /// `construction.reserveResources` names something that is not a resource.
    case unknownReserveResource(String)
    /// `construction.precision` is outside 0 to 6.
    case invalidPrecision(Int)
    /// `art.buildingScale` is outside 0.5 to 1.0.
    case invalidBuildingScale(Decimal)
}

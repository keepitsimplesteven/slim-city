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
    /// The terrain rows are not a square.
    case terrainNotSquare(rows: Int)
    /// The terrain rows are not as large as the grid at the top Hall level.
    case terrainWrongSize(rows: Int, expected: Int)
    /// A terrain row uses a letter that is not in the legend.
    case unknownTerrainLetter(String)
    /// The water tiles are not one connected group (R1a.2).
    case waterNotContiguous
    /// No water tile touches the edge of the map (R1a.2).
    case waterNotOnEdge
    /// A `terrainBonus` names an unknown resource, or has a negative `perTile`.
    case invalidTerrainBonus(building: String)
    /// `connection.root` is not a building id.
    case unknownConnectionRoot(String)
    /// No spot in the start grid can hold the Hall on plains (R9.3).
    case hallHasNoPlainsSpot
    /// A mission kind's targets are not three increasing numbers (R12.1).
    case invalidMissionTargets(kind: String)
    /// The `missions` block lists fewer than three kinds, so a day cannot get three (R3.2).
    case tooFewMissionKinds(Int)
    /// A mission kind's reward resource is not a resource.
    case unknownMissionResource(kind: String, resource: String)
    /// A mission kind's `rewardBase` is at or below 0.
    case invalidRewardBase(kind: String)
    /// A city profile misses a tradable resource, or has a value below 0.
    case invalidCityProfile(city: String)
    /// `dock.terms` is not three terms increasing in hours and share.
    case invalidTerms
    /// `dock.negotiationSlots` is below 1.
    case invalidNegotiationSlots(Int)
    /// No spot at the building's unlock level can hold a building that needs a terrain share (R5.5, R12).
    case noTerrainShareSpot(building: String)
    /// `marketplace.exchangeRate` is at or below 0.
    case invalidExchangeRate(Decimal)
}

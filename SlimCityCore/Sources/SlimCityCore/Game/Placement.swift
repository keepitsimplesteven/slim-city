import Foundation

/// Pure checks for placing, moving and upgrading (R9, R11.3, R11.5).
public enum Placement {
    /// Checks a new placement, or a move or turn when `ignoring` is the
    /// building's own id (so it does not overlap itself and costs nothing).
    public static func check(
        _ definition: BuildingDefinition, anchor: GridPosition, rotation: Int,
        in state: CityState, data: GameData, ignoring: UUID? = nil, mode: ConstructionMode = .timed
    ) throws(PlacementError) {
        if ignoring == nil {
            if definition.id == GameData.hallID {
                if state.hallLevel > 0 { throw .hallLimit }
            } else if definition.unlockLevel > state.hallLevel {
                throw .locked(level: definition.unlockLevel)
            }
        }
        if ignoring == nil, let limit = definition.maxPerCity,
           state.buildings.filter({ $0.definitionID == definition.id }).count >= limit {
            throw .limitReached
        }
        let cells = Grid.cells(definition.footprint, anchor: anchor, rotation: rotation)
        guard Grid.isInside(cells, Grid.bounds(data.grid, hallLevel: state.hallLevel)) else { throw .outOfBounds }
        try checkTerrain(definition, cells: cells, data: data)
        for other in state.buildings where other.id != ignoring {
            guard let otherDef = data.catalog.definition(for: other.definitionID) else { continue }
            let otherCells = Grid.cells(otherDef.footprint, anchor: other.anchor, rotation: other.rotation)
            if Grid.overlap(cells, otherCells) { throw .overlap }
        }
        if ignoring == nil {
            try checkFunding(
                cost: Pricing.cost(of: definition, in: state, data: data), in: state, data: data,
                mode: definition.instantBuild ? .instant : mode)
        }
    }

    /// Every footprint cell must be on terrain the building allows (R2.3). A
    /// building with no minimum overlap may stand wholly off its bonus terrain (R2.4).
    static func checkTerrain(
        _ definition: BuildingDefinition, cells: [GridPosition], data: GameData
    ) throws(PlacementError) {
        let map = data.terrainMap
        for cell in cells {
            guard let terrain = map.terrain(at: cell), definition.allowedTerrain.contains(terrain) else {
                throw .terrain
            }
        }
        if let share = definition.terrainRequired {
            let onTerrain = cells.filter { map.terrain(at: $0) == share.terrain }.count
            if onTerrain < share.requiredCells(of: cells.count) { throw .terrain }
        }
    }

    /// Scaffolds that are still being built: not ready, upgrades and the Hall included (R1).
    public static func openScaffolds(in state: CityState) -> Int {
        state.buildings.filter { b in
            guard let scaffold = b.scaffold else { return false }
            return !scaffold.ready && b.status != .ready
        }.count
    }

    /// `.timed`: a free slot is needed. `.instant`: the stockpile must pay the cost.
    private static func checkFunding(
        cost: ResourceBundle, in state: CityState, data: GameData, mode: ConstructionMode
    ) throws(PlacementError) {
        switch mode {
        case .timed:
            if openScaffolds(in: state) >= data.construction.maxOpenScaffolds { throw .tooManyScaffolds }
        case .instant:
            guard state.wallet.canAfford(cost) else { throw .notEnoughResources }
        }
    }

    /// The next upgrade a building can take: the first node not yet owned.
    public static func nextUpgrade(of building: PlacedBuilding, data: GameData) -> UpgradeNode? {
        data.catalog.definition(for: building.definitionID)?
            .upgrades.first { !building.upgradesOwned.contains($0.id) }
    }

    /// Checks starting an upgrade. The building must be open with no scaffold
    /// running (one upgrade at a time, the Hall included).
    @discardableResult
    public static func checkUpgrade(
        buildingID: UUID, nodeID: String? = nil, in state: CityState, data: GameData,
        mode: ConstructionMode = .timed
    ) throws(PlacementError) -> UpgradeNode {
        guard let building = state.building(buildingID) else { throw .notFound }
        guard let def = data.catalog.definition(for: building.definitionID) else { throw .unknownBuilding }
        guard building.status == .open else { throw .wrongStatus }
        guard building.scaffold == nil else { throw .upgradeInProgress }
        let node: UpgradeNode
        if let nodeID {
            guard let named = def.upgrade(nodeID) else { throw .unknownUpgrade }
            guard !building.upgradesOwned.contains(nodeID) else { throw .upgradeUnavailable }
            node = named
        } else {
            guard let next = nextUpgrade(of: building, data: data) else { throw .noNextUpgrade }
            node = next
        }
        let owned = building.upgradesOwned
        if !node.needs.allSatisfy(owned.contains) { throw .upgradeUnavailable }
        let blockedByOwned = owned.contains { id in def.upgrade(id)?.blocks.contains(node.id) ?? false }
        if blockedByOwned || node.blocks.contains(where: owned.contains) { throw .upgradeUnavailable }
        let open = Set(state.buildings.filter { $0.status == .open }.map(\.definitionID))
        let missing = node.requiredBuildings.filter { !open.contains($0) }
        if !missing.isEmpty { throw .needsBuildings(missing) }
        try checkFunding(cost: node.cost, in: state, data: data, mode: mode)
        return node
    }
}

import Foundation
@testable import SlimCityCore

/// Shared helpers for tests.
enum T {
    /// The real data file, with the real terrain layout.
    static let realData: GameData = { try! GameData.load() }()
    /// The real data with an all-plains map and the old flat adds put back on the
    /// Farm (+10 food), Lumber mill (+3 wood) and Quarry (+1.5 stone). Tests of
    /// effects, earning and construction use it, so they stay about adds and
    /// multipliers. Terrain and connection tests use `realData`.
    static let data: GameData = {
        let side = Grid.side(realData.grid, hallLevel: realData.hallMaxLevel)
        let rows = Array(repeating: String(repeating: "P", count: side), count: side)
        let flat: [String: Effect] = [
            "farm": Effect(id: "farm.add", kind: .add, target: "food", amount: 10),
            "mill": Effect(id: "mill.add", kind: .add, target: "wood", amount: 3),
            "quarry": Effect(id: "quarry.add", kind: .add, target: "stone", amount: Decimal(string: "1.5")!),
        ]
        let buildings = realData.buildings.map { def -> BuildingDefinition in
            guard let add = flat[def.id] else { return def }
            return BuildingDefinition(
                id: def.id, displayName: def.displayName, modelName: def.modelName, footprint: def.footprint,
                baseCost: def.baseCost, costGrowth: def.costGrowth, unlockLevel: def.unlockLevel,
                workerCapacity: def.workerCapacity, effects: [add] + def.effects, upgrades: def.upgrades,
                featureId: def.featureId, art: def.art, allowedTerrain: def.allowedTerrain,
                terrainBonus: def.terrainBonus, connectedEffects: def.connectedEffects,
                instantBuild: def.instantBuild, terrainRequired: def.terrainRequired)
        }
        let plain = GameData(replacingTerrain: TerrainRules(legend: realData.terrain.legend, rows: rows), of: realData)
        return GameData(replacingBuildings: buildings, of: plain)
    }()
    static let catalog: BuildingCatalog = data.catalog

    /// The layout of a state in the test data.
    static func layout(_ state: CityState) -> CityLayout { CityLayout.make(state, data: data) }

    static func building(
        _ def: String, at anchor: GridPosition = GridPosition(column: 0, row: 0), rotation: Int = 0,
        status: BuildingStatus = .open, upgrades: [String] = [], stationed: Int = 0,
        scaffold: Scaffold? = nil
    ) -> PlacedBuilding {
        PlacedBuilding(
            definitionID: def, anchor: anchor, rotation: rotation, status: status,
            upgradesOwned: upgrades, scaffold: scaffold, stationed: stationed)
    }

    static func state(_ buildings: PlacedBuilding...) -> CityState {
        CityState(buildings: buildings)
    }
}

extension GameData {
    /// A copy with other people rules.
    init(replacingPeople people: PeopleRules, of d: GameData) {
        self.init(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: d.construction, people: people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: d.buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: d.hooks,
            terrain: d.terrain, connection: d.connection)
    }

    /// A copy with other construction rules.
    init(replacingConstruction construction: ConstructionRules, of d: GameData) {
        self.init(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: construction, people: d.people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: d.buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: d.hooks,
            terrain: d.terrain, connection: d.connection)
    }

    /// A copy with other hooks, for tests that switch a hook on.
    init(replacingHooks hooks: [String: Hook], of d: GameData) {
        self.init(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: d.construction, people: d.people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: d.buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: hooks,
            terrain: d.terrain, connection: d.connection)
    }

    /// A copy with other buildings, for tests that need a custom definition.
    init(replacingBuildings buildings: [BuildingDefinition], of d: GameData) {
        self.init(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: d.construction, people: d.people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: d.hooks,
            terrain: d.terrain, connection: d.connection)
    }

    /// A copy with another terrain block, for tests of the map rules.
    init(replacingTerrain terrain: TerrainRules, of d: GameData) {
        self.init(
            schemaVersion: d.schemaVersion, resources: d.resources, earning: d.earning,
            construction: d.construction, people: d.people, logRetentionDays: d.logRetentionDays,
            grid: d.grid, costGrowth: d.costGrowth, buildings: d.buildings, badges: d.badges,
            hints: d.hints, onboarding: d.onboarding, hud: d.hud, art: d.art, hooks: d.hooks,
            terrain: terrain, connection: d.connection)
    }
}

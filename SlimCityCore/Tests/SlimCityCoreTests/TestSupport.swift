import Foundation
@testable import SlimCityCore

/// Shared helpers for tests.
enum T {
    static let data: GameData = { try! GameData.load() }()
    static let catalog: BuildingCatalog = data.catalog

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

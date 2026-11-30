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

/// The set of building types, built from the data file.
public struct BuildingCatalog: Equatable, Sendable {
    public let definitions: [BuildingDefinition]

    public init(definitions: [BuildingDefinition]) {
        self.definitions = definitions
    }

    public func definition(for id: String) -> BuildingDefinition? {
        definitions.first { $0.id == id }
    }

    /// The catalog in the bundled `game-data.json`. A bad bundled file is a
    /// build-time mistake, caught by the data tests, so this traps.
    public static let `default`: BuildingCatalog = {
        do { return try GameData.load().catalog } catch { fatalError("game-data.json is invalid: \(error)") }
    }()
}

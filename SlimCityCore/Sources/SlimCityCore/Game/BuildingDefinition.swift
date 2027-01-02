import Foundation

/// How wide and tall a building is, in cells, before rotation.
public struct Footprint: Equatable, Codable, Sendable, Hashable {
    public let w: Int
    public let h: Int
    public init(w: Int, h: Int) {
        self.w = w
        self.h = h
    }
}

/// One rule that adds to or multiplies a total.
public struct Effect: Equatable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case add, multiply }
    public enum Scope: String, Codable, Sendable {
        case `self`, type
        /// Reserved (hook, off). Parsed, never evaluated (R6.5).
        case neighbors
    }

    /// Names this effect so another can replace it (see `replaces`).
    public let id: String?
    public let kind: Kind
    /// A resource id, or `people`, `capacity`, `constructionWorkers`, `foodDrain`.
    public let target: String
    public let amount: Decimal
    /// Repeat once per person stationed in the building, up to its capacity.
    public let perPerson: Bool
    public let scope: Scope
    /// The id of an effect on the same building that this one takes the place of.
    public let replaces: String?

    public init(
        id: String? = nil, kind: Kind, target: String, amount: Decimal,
        perPerson: Bool = false, scope: Scope = .self, replaces: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.target = target
        self.amount = amount
        self.perPerson = perPerson
        self.scope = scope
        self.replaces = replaces
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decodeIfPresent(String.self, forKey: .id),
            kind: try c.decode(Kind.self, forKey: .kind),
            target: try c.decode(String.self, forKey: .target),
            amount: try c.decode(Decimal.self, forKey: .amount),
            perPerson: try c.decodeIfPresent(Bool.self, forKey: .perPerson) ?? false,
            scope: try c.decodeIfPresent(Scope.self, forKey: .scope) ?? .self,
            replaces: try c.decodeIfPresent(String.self, forKey: .replaces))
    }

    /// The targets an effect may name besides the four resources.
    public static let extraTargets: Set<String> = ["people", "capacity", "constructionWorkers", "foodDrain"]
}

/// One step in a building's upgrade chain (R5.3). Levels are a chain of nodes.
public struct UpgradeNode: Equatable, Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let cost: ResourceBundle
    public let effects: [Effect]
    /// Upgrade ids that must be open first.
    public let needs: [String]
    /// Upgrade ids that cannot be taken once this one is.
    public let blocks: [String]
    /// Building ids the city must own to start this upgrade.
    public let requiredBuildings: [String]
    /// What the player reads, such as "Village Hall Lv 2". Falls back to the id.
    public let displayName: String?
    public var title: String { displayName ?? id }

    public init(
        id: String, cost: ResourceBundle, effects: [Effect] = [],
        needs: [String] = [], blocks: [String] = [], requiredBuildings: [String] = [],
        displayName: String? = nil
    ) {
        self.displayName = displayName
        self.id = id
        self.cost = cost
        self.effects = effects
        self.needs = needs
        self.blocks = blocks
        self.requiredBuildings = requiredBuildings
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            cost: try c.decode(ResourceBundle.self, forKey: .cost),
            effects: try c.decodeIfPresent([Effect].self, forKey: .effects) ?? [],
            needs: try c.decodeIfPresent([String].self, forKey: .needs) ?? [],
            blocks: try c.decodeIfPresent([String].self, forKey: .blocks) ?? [],
            requiredBuildings: try c.decodeIfPresent([String].self, forKey: .requiredBuildings) ?? [],
            displayName: try c.decodeIfPresent(String.self, forKey: .displayName))
    }
}

/// Art fields for the stage renderer (R25). Parts are named layout pieces.
public struct BuildingArt: Equatable, Codable, Sendable, Hashable {
    public let piecesPerTileSide: Int
    /// Every part id this building may use.
    public let parts: [String]
    /// Four stages, each a list of part ids from `parts`.
    public let stages: [[String]]

    public init(piecesPerTileSide: Int = 2, parts: [String] = [], stages: [[String]] = [[], [], [], []]) {
        self.piecesPerTileSide = piecesPerTileSide
        self.parts = parts
        self.stages = stages
    }
}

/// A building type that can be placed. Defined only in `game-data.json`.
public struct BuildingDefinition: Equatable, Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let displayName: String
    /// Render asset key (USDZ file name stem).
    public let modelName: String
    public let footprint: Footprint
    public let baseCost: ResourceBundle
    /// Overrides the shared cost growth when set.
    public let costGrowth: Decimal?
    /// The Hall level that unlocks it.
    public let unlockLevel: Int
    public let workerCapacity: Int
    public let effects: [Effect]
    public let upgrades: [UpgradeNode]
    /// Set for a building that opens a feature screen later. Empty in the MVP.
    public let featureId: String?
    public let art: BuildingArt
    /// Terrain the footprint may stand on. Every cell must match one (R2).
    public let allowedTerrain: [Terrain]
    /// What it earns from its terrain, if anything (R3). Replaces a flat add.
    public let terrainBonus: TerrainBonus?
    /// Effects that apply only while the building is connected to the root (R6).
    public let connectedEffects: [Effect]
    /// Built at once: the stockpile pays and the building is open (R4.2).
    public let instantBuild: Bool
    /// At least this share of the footprint must stand on one terrain (the Dock's pier, R5.2).
    public let terrainRequired: TerrainShare?
    /// At most this many may stand in one city, scaffolds included (R1.4). `nil` is no limit.
    public let maxPerCity: Int?

    public init(
        id: String, displayName: String, modelName: String? = nil,
        footprint: Footprint, baseCost: ResourceBundle, costGrowth: Decimal? = nil,
        unlockLevel: Int = 1, workerCapacity: Int = 0, effects: [Effect] = [],
        upgrades: [UpgradeNode] = [], featureId: String? = nil, art: BuildingArt = BuildingArt(),
        allowedTerrain: [Terrain] = [.plains], terrainBonus: TerrainBonus? = nil,
        connectedEffects: [Effect] = [], instantBuild: Bool = false,
        terrainRequired: TerrainShare? = nil, maxPerCity: Int? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.modelName = modelName ?? id
        self.footprint = footprint
        self.baseCost = baseCost
        self.costGrowth = costGrowth
        self.unlockLevel = unlockLevel
        self.workerCapacity = workerCapacity
        self.effects = effects
        self.upgrades = upgrades
        self.featureId = featureId
        self.art = art
        self.allowedTerrain = allowedTerrain
        self.terrainBonus = terrainBonus
        self.connectedEffects = connectedEffects
        self.instantBuild = instantBuild
        self.terrainRequired = terrainRequired
        self.maxPerCity = maxPerCity
    }

    /// New fields are optional in the data file and default as in `init`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            displayName: try c.decode(String.self, forKey: .displayName),
            modelName: try c.decodeIfPresent(String.self, forKey: .modelName),
            footprint: try c.decode(Footprint.self, forKey: .footprint),
            baseCost: try c.decode(ResourceBundle.self, forKey: .baseCost),
            costGrowth: try c.decodeIfPresent(Decimal.self, forKey: .costGrowth),
            unlockLevel: try c.decode(Int.self, forKey: .unlockLevel),
            workerCapacity: try c.decode(Int.self, forKey: .workerCapacity),
            effects: try c.decode([Effect].self, forKey: .effects),
            upgrades: try c.decode([UpgradeNode].self, forKey: .upgrades),
            featureId: try c.decodeIfPresent(String.self, forKey: .featureId),
            art: try c.decode(BuildingArt.self, forKey: .art),
            allowedTerrain: try c.decodeIfPresent([Terrain].self, forKey: .allowedTerrain) ?? [.plains],
            terrainBonus: try c.decodeIfPresent(TerrainBonus.self, forKey: .terrainBonus),
            connectedEffects: try c.decodeIfPresent([Effect].self, forKey: .connectedEffects) ?? [],
            instantBuild: try c.decodeIfPresent(Bool.self, forKey: .instantBuild) ?? false,
            terrainRequired: try c.decodeIfPresent(TerrainShare.self, forKey: .terrainRequired),
            maxPerCity: try c.decodeIfPresent(Int.self, forKey: .maxPerCity))
    }

    public func upgrade(_ id: String) -> UpgradeNode? {
        upgrades.first { $0.id == id }
    }
}

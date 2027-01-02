import Foundation

/// The Health source a resource is earned from.
public enum Source: String, Codable, Sendable, Hashable, CaseIterable {
    case move, exercise, stand, steps
}

/// Where a resource's daily goal comes from: Health, or a fixed number.
public enum GoalRule: Equatable, Codable, Sendable {
    case health
    case fixed(Decimal)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let text = try? c.decode(String.self) {
            guard text == "health" else {
                throw GameDataError.malformed("goal must be \"health\" or a number, got \"\(text)\"")
            }
            self = .health
        } else {
            self = .fixed(try c.decode(Decimal.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .health: try c.encode("health")
        case .fixed(let value): try c.encode(value)
        }
    }
}

public struct ResourceRule: Equatable, Codable, Sendable {
    /// What the player reads: "Food", "Wood".
    public let displayName: String
    /// Asset catalog image name for the resource icon.
    public let icon: String
    public let source: Source
    public let goal: GoalRule
    /// Resources paid for one full ring (100%).
    public let base: Decimal
    /// When set, the resource has no daily max: progress past 100% still pays,
    /// at this share of the normal rate (gold: steps past the goal pay half).
    public let overflowRate: Decimal?
}

public struct EarningRules: Equatable, Codable, Sendable {
    public struct Overflow: Equatable, Codable, Sendable {
        public let rate: Decimal
        public let maxRaw: Decimal
    }
    public let cap: Decimal
    public let overflow: Overflow
    public let catchUpDays: Int
}

public struct ConstructionRules: Equatable, Codable, Sendable {
    public let workerCurve: [Decimal]
    public let maxWorkersPerScaffold: Int
    /// Scaffolds open at once (new buildings, upgrades and the Hall share them).
    public let maxOpenScaffolds: Int
    /// Added to a scaffold's worker count as its share weight for earned resources.
    public let scaffoldBaseWeight: Decimal
    /// Units one worker (curve 1.0) moves from the stockpile in 24 hours, per resource id.
    public let pullPerDay: [String: Decimal]
    /// Resource ids kept for people before scaffolds get any earned amount.
    public let reserveResources: [String]
    /// Decimal places the allocator rounds to.
    public let precision: Int
}

public struct PeopleRules: Equatable, Codable, Sendable {
    public let foodPerPersonDay: Decimal
    public let freeFoodPerPersonDay: Decimal
    public let foodIntervalMinutes: Int
    public let graceDays: Int
}

public struct GridRules: Equatable, Codable, Sendable {
    public let start: Int
    public let growthPerLevel: Int
    public init(start: Int, growthPerLevel: Int) {
        self.start = start
        self.growthPerLevel = growthPerLevel
    }
}

public struct BadgeRule: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public let icon: String
    public let priority: Int
    public let reason: String
    /// The building sheet part a tap opens.
    public let opens: String
}

public struct HintRule: Equatable, Codable, Sendable, Identifiable {
    public let id: String
    public let trigger: String
    public let text: String
    /// An element id the app maps to a view.
    public let target: String
}

public struct HallStart: Equatable, Codable, Sendable {
    public let note: String
    /// `open` (placed done and working) or `scaffold`.
    public let hallStatus: String
    public let hallCost: ResourceBundle
    public let autoAssignWorkers: Int
}

public struct OnboardingStep: Equatable, Codable, Sendable {
    public let kind: String
    public let text: String?
    public let button: String?
    public let ghost: Bool?
    /// A key of `onboarding.hallStarts`.
    public let hallStart: String?
    public let wallet: ResourceBundle?
    public let people: Int?
    public let constructionCap: Int?
    public let retroactiveDays: Int?
    public let after: String?
    public let `where`: String?
}

public struct OnboardingScript: Equatable, Codable, Sendable {
    public let hallStarts: [String: HallStart]
    public let steps: [OnboardingStep]
}

public struct HudRules: Equatable, Codable, Sendable {
    public let capColor: String
    public let syncFadeMinutes: Int
    /// Minutes since the last sync after which the stale-data note shows.
    public let staleSyncMinutes: Int
    public let staleNote: String
    public let payoutForm: String
    public let notificationsPerDay: Int
}

public struct ArtRules: Equatable, Codable, Sendable {
    public let partsLimit: Int
    public let scaffoldName: String
    /// Drawn size of a building as a fraction of its footprint.
    public let buildingScale: Decimal
}

/// A switched-off feature: a named boolean and a note on what turns it on.
public struct Hook: Equatable, Codable, Sendable {
    public let on: Bool
    public let note: String
}

/// The whole data file (`game-data.json`). Every tunable lives here (R2, R5).
public struct GameData: Equatable, Codable, Sendable {
    public let schemaVersion: Int
    public let resources: [String: ResourceRule]
    public let earning: EarningRules
    public let construction: ConstructionRules
    public let people: PeopleRules
    public let logRetentionDays: Int
    public let grid: GridRules
    /// Shared default cost growth per copy owned.
    public let costGrowth: Decimal
    public let buildings: [BuildingDefinition]
    public let badges: [BadgeRule]
    public let hints: [HintRule]
    public let onboarding: OnboardingScript
    public let hud: HudRules
    public let art: ArtRules
    public let hooks: [String: Hook]
    public let terrain: TerrainRules
    public let connection: ConnectionRules
    /// Town buildings (R10.6). A file without these blocks loads with empty rules,
    /// and `validate()` skips an empty block.
    public var missions: MissionRules = .empty
    public var marketplace: MarketplaceRules = .empty
    public var dock: DockRules = .empty

    fileprivate enum CodingKeys: String, CodingKey {
        case schemaVersion, resources, earning, construction, people, logRetentionDays, grid, costGrowth
        case buildings, badges, hints, onboarding, hud, art, hooks, terrain, connection
        case missions, marketplace, dock
    }

    public var catalog: BuildingCatalog { BuildingCatalog(definitions: buildings) }

    /// The terrain map. `validate()` has already checked it, so a bad map reads as empty.
    public var terrainMap: TerrainMap { (try? TerrainMap(terrain)) ?? .empty }

    /// The rule for one resource.
    public func rule(for type: ResourceType) -> ResourceRule? { resources[type.rawValue] }

    /// The daily max in ring fractions (1.5 = 150%), or nil when the resource has none.
    public func dailyCap(for type: ResourceType) -> Decimal? {
        guard let rule = rule(for: type) else { return earning.cap }
        return rule.overflowRate == nil ? earning.cap : nil
    }
}

// In an extension so the memberwise initializer stays (tests use it).
extension GameData {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        resources = try c.decode([String: ResourceRule].self, forKey: .resources)
        earning = try c.decode(EarningRules.self, forKey: .earning)
        construction = try c.decode(ConstructionRules.self, forKey: .construction)
        people = try c.decode(PeopleRules.self, forKey: .people)
        logRetentionDays = try c.decode(Int.self, forKey: .logRetentionDays)
        grid = try c.decode(GridRules.self, forKey: .grid)
        costGrowth = try c.decode(Decimal.self, forKey: .costGrowth)
        buildings = try c.decode([BuildingDefinition].self, forKey: .buildings)
        badges = try c.decode([BadgeRule].self, forKey: .badges)
        hints = try c.decode([HintRule].self, forKey: .hints)
        onboarding = try c.decode(OnboardingScript.self, forKey: .onboarding)
        hud = try c.decode(HudRules.self, forKey: .hud)
        art = try c.decode(ArtRules.self, forKey: .art)
        hooks = try c.decode([String: Hook].self, forKey: .hooks)
        terrain = try c.decode(TerrainRules.self, forKey: .terrain)
        connection = try c.decode(ConnectionRules.self, forKey: .connection)
        missions = try c.decodeIfPresent(MissionRules.self, forKey: .missions) ?? .empty
        marketplace = try c.decodeIfPresent(MarketplaceRules.self, forKey: .marketplace) ?? .empty
        dock = try c.decodeIfPresent(DockRules.self, forKey: .dock) ?? .empty
    }
}

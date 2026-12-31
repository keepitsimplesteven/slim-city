import Foundation

extension GameData {
    /// Badge ids the code has a predicate for (R20.3). A new id needs code.
    public static let knownBadgeIDs: Set<String> = ["ready", "needsWorkers", "needsFood", "starved", "connected"]
    /// Hint triggers the app can raise (R23.2).
    public static let knownHintTriggers: Set<String> = [
        "hallPlaced", "firstScaffold", "scaffoldNoWorkers", "firstReady", "foodZero",
    ]
    /// Hooks the file must list, all present (R30.2).
    public static let requiredHooks: Set<String> = [
        "foodPenalty", "neighborBonuses", "typedInFilter", "ringOverflow",
        "minimalPayoutForm", "boosters",
    ]
    /// The Village Hall's catalog id. Its upgrade nodes are `hall.2` ... `hall.N`.
    public static let hallID = "hall"

    /// Loads and checks the bundled `game-data.json`.
    public static func load() throws -> GameData {
        guard let url = Bundle.module.url(forResource: "game-data", withExtension: "json") else {
            throw GameDataError.malformed("game-data.json is not in the bundle")
        }
        return try decode(Data(contentsOf: url))
    }

    /// Decodes data and runs every check. Throws a `GameDataError`.
    public static func decode(_ data: Data) throws -> GameData {
        let parsed: GameData
        do {
            parsed = try JSONDecoder().decode(GameData.self, from: data)
        } catch let error as GameDataError {
            throw error
        } catch {
            throw GameDataError.malformed(String(describing: error))
        }
        try parsed.validate()
        return parsed
    }

    /// The highest Hall level: one plus the Hall's upgrade nodes.
    public var hallMaxLevel: Int {
        (buildings.first { $0.id == Self.hallID }?.upgrades.count ?? 0) + 1
    }

    public func validate() throws {
        for type in ResourceType.allCases where resources[type.rawValue] == nil {
            throw GameDataError.missingResource(type.rawValue)
        }
        for key in resources.keys where ResourceType(rawValue: key) == nil {
            throw GameDataError.unknownResource(key)
        }

        try validateConstruction()

        var seen = Set<String>()
        for building in buildings {
            if !seen.insert(building.id).inserted { throw GameDataError.duplicateBuilding(building.id) }
        }
        guard let hall = buildings.first(where: { $0.id == Self.hallID }) else { throw GameDataError.missingHall }
        for (index, node) in hall.upgrades.enumerated() where node.id != "\(Self.hallID).\(index + 2)" {
            throw GameDataError.hallLevelMissingNode(level: index + 2)
        }
        let maxLevel = hallMaxLevel

        for b in buildings {
            if b.footprint.w < 1 || b.footprint.h < 1 { throw GameDataError.invalidFootprint(building: b.id) }
            if !(1...maxLevel).contains(b.unlockLevel) {
                throw GameDataError.unlockLevelOutOfRange(building: b.id, level: b.unlockLevel)
            }
            try validateEffects(b.effects + b.upgrades.flatMap(\.effects) + b.connectedEffects, in: b)
            if let bonus = b.terrainBonus, ResourceType(rawValue: bonus.target) == nil || bonus.perTile < 0 {
                throw GameDataError.invalidTerrainBonus(building: b.id)
            }
            let upgradeIDs = Set(b.upgrades.map(\.id))
            for node in b.upgrades {
                for id in node.needs + node.blocks where !upgradeIDs.contains(id) {
                    throw GameDataError.unknownUpgrade(building: b.id, id: id)
                }
                for id in node.requiredBuildings where !seen.contains(id) {
                    throw GameDataError.unknownBuilding(id)
                }
            }
            if b.art.stages.count != 4 {
                throw GameDataError.wrongStageCount(building: b.id, count: b.art.stages.count)
            }
            for (index, stage) in b.art.stages.enumerated() where stage.count > art.partsLimit {
                throw GameDataError.tooManyStageParts(
                    building: b.id, stage: index + 1, count: stage.count, limit: art.partsLimit)
            }
            for part in b.art.stages.flatMap({ $0 }) where !b.art.parts.contains(part) {
                throw GameDataError.unknownStagePart(building: b.id, part: part)
            }
        }

        try validateTerrain(maxLevel: maxLevel)
        try validateTerrainShareSpots()

        for badge in badges where !Self.knownBadgeIDs.contains(badge.id) {
            throw GameDataError.unknownBadge(badge.id)
        }
        for hint in hints where !Self.knownHintTriggers.contains(hint.trigger) {
            throw GameDataError.unknownHintTrigger(hint: hint.id, trigger: hint.trigger)
        }
        for step in onboarding.steps {
            if let start = step.hallStart, onboarding.hallStarts[start] == nil {
                throw GameDataError.unknownHallStart(start)
            }
        }
        for name in Self.requiredHooks.sorted() where hooks[name] == nil {
            throw GameDataError.missingHook(name)
        }
        try validateTown()
    }

    /// R12: the town building blocks. An absent (empty) block is skipped.
    private func validateTown() throws {
        if missions != .empty, missions.kinds.count < 3 { throw GameDataError.tooFewMissionKinds(missions.kinds.count) }
        for kind in missions.kinds {
            let t = kind.targets
            if t.count != 3 || !(t[0] < t[1] && t[1] < t[2]) {
                throw GameDataError.invalidMissionTargets(kind: kind.id)
            }
            if ResourceType(rawValue: kind.resource) == nil {
                throw GameDataError.unknownMissionResource(kind: kind.id, resource: kind.resource)
            }
            if kind.rewardBase <= 0 { throw GameDataError.invalidRewardBase(kind: kind.id) }
        }
        if marketplace != .empty, marketplace.exchangeRate <= 0 {
            throw GameDataError.invalidExchangeRate(marketplace.exchangeRate)
        }
        if dock != .empty {
            if dock.negotiationSlots < 1 { throw GameDataError.invalidNegotiationSlots(dock.negotiationSlots) }
            let terms = dock.terms
            if terms.count != 3
                || !(terms[0].hours < terms[1].hours && terms[1].hours < terms[2].hours)
                || !(terms[0].share < terms[1].share && terms[1].share < terms[2].share)
            {
                throw GameDataError.invalidTerms
            }
            for city in dock.cities {
                let ok = dock.tradable.allSatisfy { (city.profile[$0] ?? -1) >= 0 }
                    && city.profile.values.allSatisfy { $0 >= 0 }
                if !ok { throw GameDataError.invalidCityProfile(city: city.id) }
            }
        }
    }

    /// R1 and R9: the map is as large as the grid at the top Hall level, uses only
    /// legend letters, keeps water in one body on the edge, and leaves room for the Hall.
    private func validateTerrain(maxLevel: Int) throws {
        let map = try TerrainMap(terrain)
        let expected = Grid.side(grid, hallLevel: maxLevel)
        if map.side != expected { throw GameDataError.terrainWrongSize(rows: map.side, expected: expected) }
        try map.validateWater()
        if !buildings.contains(where: { $0.id == connection.root }) {
            throw GameDataError.unknownConnectionRoot(connection.root)
        }
        guard let hall = buildings.first(where: { $0.id == Self.hallID }) else { return }
        let start = Grid.bounds(grid, hallLevel: 1)
        let fits = (start.minRow...start.maxRow).contains { row in
            (start.minColumn...start.maxColumn).contains { column in
                let cells = Grid.cells(hall.footprint, anchor: GridPosition(column: column, row: row), rotation: 0)
                return Grid.isInside(cells, start)
                    && cells.allSatisfy { cell in
                        guard let terrain = map.terrain(at: cell) else { return false }
                        return hall.allowedTerrain.contains(terrain)
                    }
            }
        }
        if !fits { throw GameDataError.hallHasNoPlainsSpot }
    }

    /// R5.5, R12: a building that needs a terrain share (the Dock) has at least one
    /// legal spot, in any turn, inside the grid at its unlock level.
    private func validateTerrainShareSpots() throws {
        for b in buildings where b.terrainRequired != nil {
            let bounds = Grid.bounds(grid, hallLevel: b.unlockLevel)
            let found = (bounds.minRow...bounds.maxRow).contains { row in
                (bounds.minColumn...bounds.maxColumn).contains { column in
                    (0..<4).contains { rotation in
                        let anchor = GridPosition(column: column, row: row)
                        let cells = Grid.cells(b.footprint, anchor: anchor, rotation: rotation)
                        return Grid.isInside(cells, bounds)
                            && (try? Placement.checkTerrain(b, cells: cells, data: self)) != nil
                    }
                }
            }
            if !found { throw GameDataError.noTerrainShareSpot(building: b.id) }
        }
    }

    private func validateConstruction() throws {
        if construction.maxOpenScaffolds < 1 {
            throw GameDataError.invalidMaxOpenScaffolds(construction.maxOpenScaffolds)
        }
        if construction.scaffoldBaseWeight < 0 {
            throw GameDataError.invalidScaffoldBaseWeight(construction.scaffoldBaseWeight)
        }
        for type in ResourceType.allCases {
            guard let pull = construction.pullPerDay[type.rawValue], pull > 0 else {
                throw GameDataError.invalidPullPerDay(resource: type.rawValue)
            }
        }
        for key in construction.reserveResources where ResourceType(rawValue: key) == nil {
            throw GameDataError.unknownReserveResource(key)
        }
        if !(0...6).contains(construction.precision) {
            throw GameDataError.invalidPrecision(construction.precision)
        }
        if art.buildingScale < Decimal(string: "0.5")! || art.buildingScale > 1 {
            throw GameDataError.invalidBuildingScale(art.buildingScale)
        }
    }

    private func validateEffects(_ effects: [Effect], in b: BuildingDefinition) throws {
        let ids = Set(effects.compactMap(\.id))
        for effect in effects {
            if ResourceType(rawValue: effect.target) == nil && !Effect.extraTargets.contains(effect.target) {
                throw GameDataError.unknownEffectTarget(building: b.id, target: effect.target)
            }
            if let replaced = effect.replaces, !ids.contains(replaced) {
                throw GameDataError.unknownEffect(building: b.id, id: replaced)
            }
        }
    }
}

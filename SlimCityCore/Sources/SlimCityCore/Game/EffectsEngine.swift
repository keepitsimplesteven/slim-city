import Foundation

/// Where an applied effect came from, so the UI can show the parts (R8).
public enum EffectSource: Sendable, Hashable {
    /// Listed in the building or its upgrades.
    case base
    /// `perTile x matching tiles` from the building's `terrainBonus` (R3).
    case terrain
    /// From the building's `connectedEffects` while it is connected (R6).
    case connected
}

/// Totals from open buildings (R6): `(sum of adds) x (product of multipliers)`.
///
/// Only `open` buildings count. A scaffold adds nothing. A building being
/// upgraded stays open, so it keeps its old effects until the upgrade opens.
/// The reserved `neighbors` scope is parsed and ignored.
///
/// Every function takes the `CityLayout` of the same state. It is required, not
/// defaulted, so a call site that forgets terrain and connection does not compile.
public enum EffectsEngine {
    public static func total(
        _ resource: ResourceType, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> Decimal {
        total(target: resource.rawValue, in: state, catalog: catalog, layout: layout)
    }

    public static func total(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> Decimal {
        adds(target: target, in: state, catalog: catalog, layout: layout)
            * multiplier(target: target, in: state, catalog: catalog, layout: layout)
    }

    /// The sum of every add for a target. 0 when there is none.
    public static func adds(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> Decimal {
        let parts = addParts(target: target, in: state, catalog: catalog, layout: layout)
        return parts.base + parts.terrain
    }

    /// The adds for a target, split into those listed on buildings and those from terrain.
    /// Connected adds count with `base`.
    public static func addParts(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> (base: Decimal, terrain: Decimal) {
        var base: Decimal = 0, terrain: Decimal = 0
        for (effect, persons, source) in applied(target: target, in: state, catalog: catalog, layout: layout)
        where effect.kind == .add {
            let amount = effect.amount * Decimal(persons)
            if source == .terrain { terrain += amount } else { base += amount }
        }
        return (base, terrain)
    }

    /// The product of every multiplier for a target. 1 when there is none.
    public static func multiplier(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> Decimal {
        let parts = multiplierParts(target: target, in: state, catalog: catalog, layout: layout)
        return parts.perPerson * parts.connected * parts.other
    }

    /// The multipliers for a target, split in three: those that repeat per
    /// stationed person (the workers' bonus), those from connection, and the
    /// rest. Their product is `multiplier`.
    public static func multiplierParts(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> (perPerson: Decimal, connected: Decimal, other: Decimal) {
        var perPerson: Decimal = 1, connected: Decimal = 1, other: Decimal = 1
        for (effect, persons, source) in applied(target: target, in: state, catalog: catalog, layout: layout)
        where effect.kind == .multiply {
            for _ in 0..<persons {
                if source == .connected { connected *= effect.amount }
                else if effect.perPerson { perPerson *= effect.amount }
                else { other *= effect.amount }
            }
        }
        return (perPerson, connected, other)
    }

    /// How many people a building can hold: its definition plus `capacity` adds,
    /// connected ones included while it is connected.
    public static func capacity(
        of building: PlacedBuilding, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> Int {
        guard let def = catalog.definition(for: building.definitionID) else { return 0 }
        let open = state.buildings.filter { $0.status == .open }
        return capacity(
            def: def,
            effective: effects(of: building, def: def, among: open) + connectedEffects(of: building, def: def, layout: layout))
    }

    private static func capacity(def: BuildingDefinition, effective: [Effect]) -> Int {
        def.workerCapacity + effective
            .filter { $0.kind == .add && $0.target == "capacity" && !$0.perPerson }
            .reduce(0) { $0 + Int(truncating: $1.amount as NSDecimalNumber) }
    }

    /// Every effect that counts for a target, with how many times it repeats and where it came from.
    private static func applied(
        target: String, in state: CityState, catalog: BuildingCatalog, layout: CityLayout
    ) -> [(effect: Effect, persons: Int, source: EffectSource)] {
        let open = state.buildings.filter { $0.status == .open }
        var result: [(Effect, Int, EffectSource)] = []
        for building in open {
            guard let def = catalog.definition(for: building.definitionID) else { continue }
            let effective = effects(of: building, def: def, among: open)
            let connected = connectedEffects(of: building, def: def, layout: layout)
            let capacity = capacity(def: def, effective: effective + connected)
            let people = min(building.stationed, capacity)
            for effect in effective where effect.target == target {
                let repeats = effect.perPerson ? people : 1
                if repeats > 0 { result.append((effect, repeats, .base)) }
            }
            if let bonus = def.terrainBonus, bonus.target == target,
               let tiles = layout.matchingTiles[building.id], tiles > 0 {
                let add = Effect(kind: .add, target: target, amount: bonus.perTile * Decimal(tiles))
                result.append((add, 1, .terrain))
            }
            for effect in connected where effect.target == target {
                let repeats = effect.perPerson ? people : 1
                if repeats > 0 { result.append((effect, repeats, .connected)) }
            }
        }
        return result
    }

    /// The building's connected effects while it is connected. `neighbors` stays unevaluated.
    private static func connectedEffects(
        of building: PlacedBuilding, def: BuildingDefinition, layout: CityLayout
    ) -> [Effect] {
        guard layout.connected.contains(building.id) else { return [] }
        return def.connectedEffects.filter { $0.scope == .self }
    }

    /// A building's own `self` effects plus every `type` effect from open
    /// copies of its type, with replaced effects removed.
    private static func effects(
        of building: PlacedBuilding, def: BuildingDefinition, among open: [PlacedBuilding]
    ) -> [Effect] {
        func nodeEffects(_ ids: [String]) -> [Effect] {
            ids.compactMap { def.upgrade($0) }.flatMap(\.effects)
        }
        let own = (def.effects + nodeEffects(building.upgradesOwned)).filter { $0.scope == .self }
        // Type effects come once per source (the base list, or an upgrade node),
        // whichever open copy holds it, and apply to every copy.
        let copies = open.filter { $0.definitionID == building.definitionID }
        var nodeIDs: [String] = []
        for id in copies.flatMap(\.upgradesOwned) where !nodeIDs.contains(id) { nodeIDs.append(id) }
        let typed = (def.effects + nodeEffects(nodeIDs)).filter { $0.scope == .type }
        let all = own + typed
        let replaced = Set(all.compactMap(\.replaces))
        return all.filter { effect in effect.id.map { !replaced.contains($0) } ?? true }
    }
}

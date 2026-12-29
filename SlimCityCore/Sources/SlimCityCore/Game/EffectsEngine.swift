import Foundation

/// Totals from open buildings (R6): `(sum of adds) x (product of multipliers)`.
///
/// Only `open` buildings count. A scaffold and a ready building add nothing. A
/// building being upgraded stays open, so it keeps its old effects until the
/// upgrade opens. The reserved `neighbors` scope is parsed and ignored.
public enum EffectsEngine {
    public static func total(_ resource: ResourceType, in state: CityState, catalog: BuildingCatalog) -> Decimal {
        total(target: resource.rawValue, in: state, catalog: catalog)
    }

    public static func total(target: String, in state: CityState, catalog: BuildingCatalog) -> Decimal {
        adds(target: target, in: state, catalog: catalog) * multiplier(target: target, in: state, catalog: catalog)
    }

    /// The sum of every add for a target. 0 when there is none.
    public static func adds(target: String, in state: CityState, catalog: BuildingCatalog) -> Decimal {
        var sum: Decimal = 0
        for (effect, persons) in applied(target: target, in: state, catalog: catalog) where effect.kind == .add {
            sum += effect.amount * Decimal(persons)
        }
        return sum
    }

    /// The product of every multiplier for a target. 1 when there is none.
    public static func multiplier(target: String, in state: CityState, catalog: BuildingCatalog) -> Decimal {
        var product: Decimal = 1
        for (effect, persons) in applied(target: target, in: state, catalog: catalog) where effect.kind == .multiply {
            for _ in 0..<persons { product *= effect.amount }
        }
        return product
    }

    /// The multipliers for a target, split in two: those that repeat per stationed
    /// person (the workers' bonus) and the rest. Their product is `multiplier`.
    public static func multiplierParts(
        target: String, in state: CityState, catalog: BuildingCatalog
    ) -> (perPerson: Decimal, other: Decimal) {
        var perPerson: Decimal = 1, other: Decimal = 1
        for (effect, persons) in applied(target: target, in: state, catalog: catalog) where effect.kind == .multiply {
            for _ in 0..<persons {
                if effect.perPerson { perPerson *= effect.amount } else { other *= effect.amount }
            }
        }
        return (perPerson, other)
    }

    /// How many people a building can hold: its definition plus `capacity` adds.
    public static func capacity(of building: PlacedBuilding, in state: CityState, catalog: BuildingCatalog) -> Int {
        guard let def = catalog.definition(for: building.definitionID) else { return 0 }
        let open = state.buildings.filter { $0.status == .open }
        return capacity(def: def, effective: effects(of: building, def: def, among: open))
    }

    private static func capacity(def: BuildingDefinition, effective: [Effect]) -> Int {
        def.workerCapacity + effective
            .filter { $0.kind == .add && $0.target == "capacity" && !$0.perPerson }
            .reduce(0) { $0 + Int(truncating: $1.amount as NSDecimalNumber) }
    }

    /// Every effect that counts for a target, with how many times it repeats.
    private static func applied(
        target: String, in state: CityState, catalog: BuildingCatalog
    ) -> [(effect: Effect, persons: Int)] {
        let open = state.buildings.filter { $0.status == .open }
        var result: [(Effect, Int)] = []
        for building in open {
            guard let def = catalog.definition(for: building.definitionID) else { continue }
            let effective = effects(of: building, def: def, among: open)
            let capacity = capacity(def: def, effective: effective)
            let people = min(building.stationed, capacity)
            for effect in effective where effect.target == target {
                let repeats = effect.perPerson ? people : 1
                if repeats > 0 { result.append((effect, repeats)) }
            }
        }
        return result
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

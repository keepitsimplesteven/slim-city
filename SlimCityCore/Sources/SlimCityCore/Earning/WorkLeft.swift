import Foundation

/// How much real-life work a ring bar still needs (R12.10). No effort number:
/// the amount is in the source's own unit (minutes, hours, kcal, steps).
public enum WorkLeft: Equatable, Sendable {
    /// The bar is full.
    case done
    /// Workers are 0, so nothing fills.
    case noWorkers
    case amount(Decimal, Source)
}

public enum RealLifeWork {
    /// `progressNeeded = remaining / (base x assemble x curve(workers))`, shown
    /// as `progressNeeded x goal` in the source unit. `goal` is today's goal for
    /// that source. It follows the worker count, so it changes when workers do.
    public static func left(
        _ resource: ResourceType, scaffold: Scaffold, goal: Decimal, data: GameData
    ) -> WorkLeft {
        let remaining = scaffold.cost[resource] - scaffold.gathered[resource]
        guard remaining > 0, let rule = data.rule(for: resource) else { return .done }
        let speed = rule.base * data.construction.assemble
            * EarningEngine.curve(workers: scaffold.workers, data: data)
        guard speed > 0 else { return .noWorkers }
        return .amount(remaining / speed * goal, rule.source)
    }
}

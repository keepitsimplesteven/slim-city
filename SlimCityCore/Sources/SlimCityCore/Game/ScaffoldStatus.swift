import Foundation

/// Pure display helpers for a scaffold's status line (R12). They never invent a
/// number: when something is unknown they say so with an empty result or nil.
public enum ScaffoldStatus {
    /// Resources the scaffold still needs that the stockpile does not have, so
    /// workers cannot pull them. Empty when there are no workers (that case
    /// shows "needs a worker") or the scaffold is finished.
    public static func waitingOn(_ scaffold: Scaffold, stock: ResourceBundle) -> [ResourceType] {
        guard !scaffold.ready, scaffold.workers > 0 else { return [] }
        return ResourceType.allCases.filter { type in
            scaffold.cost[type] - scaffold.gathered[type] > 0 && stock[type] <= 0
        }
    }

    /// Hours until the scaffold fills by pulling alone, at today's pace.
    /// Nil when it cannot be told: no workers, or the stockpile holds less of a
    /// needed resource than is missing (an earn might cover it, might not).
    ///
    /// shortcut: ignores other scaffolds drawing on the same stock and the food
    /// reserve; upgrade to a replay dry-run when that matters.
    public static func etaHours(_ scaffold: Scaffold, stock: ResourceBundle, data: GameData) -> Decimal? {
        guard !scaffold.ready, scaffold.workers > 0 else { return nil }
        let curve = EarningEngine.curve(workers: scaffold.workers, data: data)
        var hours: Decimal = 0
        for type in ResourceType.allCases {
            let need = scaffold.cost[type] - scaffold.gathered[type]
            guard need > 0 else { continue }
            guard stock[type] >= need, let perDay = data.construction.pullPerDay[type.rawValue], perDay > 0, curve > 0 else {
                return nil
            }
            hours = max(hours, need * 24 / (perDay * curve * BuildSpeed.scale))
        }
        return hours
    }
}

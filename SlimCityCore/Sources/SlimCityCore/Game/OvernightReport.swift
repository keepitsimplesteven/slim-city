import Foundation

/// What happened while the app was away (R10): per scaffold, what came from
/// workouts and what from stock, builds that became ready and when, what went
/// to the stockpile, and what each day paid. Pure; built from one sync.
public struct OvernightReport: Equatable, Sendable {
    public struct Line: Equatable, Sendable, Identifiable {
        public let id: UUID
        public let definitionID: String
        /// From workouts.
        public let earned: ResourceBundle
        /// From stock.
        public let pulled: ResourceBundle
        /// When the scaffold filled, if it did during this gap.
        public let readyAt: Date?
    }

    public struct DayPayout: Equatable, Sendable {
        public let day: DayKey
        public let amount: ResourceBundle
    }

    public let scaffolds: [Line]
    /// Earned resources no scaffold could take.
    public let toStockpile: ResourceBundle
    /// What each day in the sync window paid, oldest first.
    public let dayPayouts: [DayPayout]
    public let foodEaten: Decimal
    /// Contracts that settled in the gap, oldest first (R7.14).
    public let contracts: [ContractLogEntry]

    /// Nil when nothing was gained: no scaffold moved, nothing was earned and no contract settled.
    public static func make(
        events: [EarnEvent], replay: ReplayResult, contracts: [ContractLogEntry] = []
    ) -> OvernightReport? {
        var earned: [UUID: ResourceBundle] = [:]
        var pulled: [UUID: ResourceBundle] = [:]
        var ready: [UUID: Date] = [:]
        for timed in replay.changes {
            switch timed.change {
            case .earned(let id, let amount): earned[id] = (earned[id] ?? .zero) + amount
            case .pulled(let id, let amount): pulled[id] = (pulled[id] ?? .zero) + amount
            case .ready(let id): ready[id] = timed.time
            default: break
            }
        }
        let lines = replay.state.buildings.compactMap { b -> Line? in
            guard earned[b.id] != nil || pulled[b.id] != nil || ready[b.id] != nil else { return nil }
            return Line(id: b.id, definitionID: b.definitionID, earned: earned[b.id] ?? .zero,
                        pulled: pulled[b.id] ?? .zero, readyAt: ready[b.id])
        }
        var byDay: [DayKey: ResourceBundle] = [:]
        for e in events { byDay[e.day] = (byDay[e.day] ?? .zero) + ResourceBundle([e.resource: e.amount]) }
        let days = byDay.keys.sorted().map { DayPayout(day: $0, amount: byDay[$0] ?? .zero) }
        let report = OvernightReport(
            scaffolds: lines, toStockpile: replay.earnedToStock, dayPayouts: days, foodEaten: replay.foodReport.eaten,
            contracts: contracts)
        return lines.isEmpty && replay.earnedToStock.isEmpty && days.isEmpty && contracts.isEmpty ? nil : report
    }
}

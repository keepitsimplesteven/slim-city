import Foundation

/// A display-only look at the city as a real sync with no new events would
/// leave it at `to`. It runs `ConstructionReplay` on a copy and returns the
/// copy. The caller must never store it: a real sync replays again from the
/// saved `lastPullAt`, so saved projected values would be pulled twice.
public enum ConstructionProjection {
    public struct Result: Equatable, Sendable {
        /// Exactly what `ConstructionReplay.run(..., events: [])` gives at `to`.
        public let replayed: CityState
        /// Scaffolds the replay would finish by `to`. Nothing is marked ready here.
        public let finishing: [UUID]

        /// What to draw: the replayed wallet and gathered amounts, with every
        /// scaffold's ready flag and status as saved. Readiness comes from a real sync.
        public func display(over base: CityState) -> CityState {
            var shown = base
            shown.wallet = replayed.wallet
            for i in shown.buildings.indices {
                guard var scaffold = shown.buildings[i].scaffold, !scaffold.ready, shown.buildings[i].status != .ready,
                      let after = replayed.building(shown.buildings[i].id) else { continue }
                // A scaffold the replay finished is shown full; its ready flag stays unset.
                scaffold.gathered = after.scaffold?.gathered ?? scaffold.cost
                shown.buildings[i].scaffold = scaffold
            }
            return shown
        }
    }

    /// True when a replay could change a scaffold: timed mode and at least one
    /// unfinished scaffold with a cost. This is the whole cost of a tick otherwise.
    public static func hasOpenScaffold(_ state: CityState, mode: ConstructionMode) -> Bool {
        guard mode == .timed else { return false }
        return state.buildings.contains { b in
            guard let s = b.scaffold else { return false }
            return !s.ready && b.status != .ready && !s.cost.isEmpty
        }
    }

    /// Nil when nothing is open (the base city would come back unchanged).
    public static func project(
        _ state: CityState, food: FoodState, from: Date, to: Date, data: GameData, mode: ConstructionMode
    ) -> Result? {
        guard hasOpenScaffold(state, mode: mode), from < to else { return nil }
        let replay = ConstructionReplay.run(state, events: [], food: food, from: from, to: to, data: data, mode: mode)
        let finishing = replay.changes.compactMap { change -> UUID? in
            if case .ready(let id) = change.change { return id }
            return nil
        }
        return Result(replayed: replay.state, finishing: finishing)
    }
}
